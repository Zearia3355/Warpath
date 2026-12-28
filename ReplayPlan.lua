-- Warpath: ReplayPlan
-- What a replay shows and when, worked out before it plays
-- (docs/design/replay.md): the way you went, tidied; how you got from one
-- place to the next; how fast each part goes; and the camera's whole path.
-- Nothing here draws. Replay.lua plays what Plan.Build returns.
--
-- Two clocks: t is the real time something happened, u is seconds into the
-- replay. Places are yards on one plane holding both continents, y down.
local ADDON, ns = ...
local Path = ns.Path

local db
ns.OnBind(function() db = ns.db end)

local Plan = {}
ns.ReplayPlan = Plan

local floor, sqrt, exp, log, abs = math.floor, math.sqrt, math.exp, math.log, math.abs
local max, min, atan2 = math.max, math.min, math.atan2

local function Clamp(v, a, b) return v < a and a or v > b and b or v end
local function Ease(v) v = Clamp(v, 0, 1) return v * v * (3 - 2 * v) end
local function Mix(a, b, f) return a + (b - a) * f end
local function Dist(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
Plan.Clamp, Plan.Ease, Plan.Mix, Plan.Dist = Clamp, Ease, Mix, Dist

---------------------------------------------------------------------------
-- One plane
---------------------------------------------------------------------------

-- Where each continent's map starts across the plane. Their maps overlap in
-- open sea, which the art's soft edges blend.
local EAST = { [1414] = 0, [1415] = 22000 }
local CITY = { [1453] = 1429, [1454] = 1411, [1455] = 1426, [1456] = 1412, [1457] = 1438, [1458] = 1420 }
Plan.CITY = CITY -- a city's map, and the zone round it

local rects, islands = {}, 0
local function Overlap(mapID, on)
    local ok, x0, x1, y0, y1 = pcall(C_Map.GetMapRectOnMap, mapID, on)
    if ok and x0 and x1 and x1 > x0 then return x0, x1, y0, y1 end
end

-- A map's place on the plane: { x, y, w, h, on = continent }. A map the game
-- can't put on a continent gets a place of its own, far from the others.
function Plan.Rect(mapID)
    local r = rects[mapID]
    if r then return r end
    if EAST[mapID] then
        local w = Path.Width(mapID)
        r = { x = EAST[mapID], y = 0, w = w, h = w * 668 / 1002, on = mapID, continent = true }
    else
        for on in pairs(EAST) do
            local x0, x1, y0, y1 = Overlap(mapID, on)
            if x0 then
                local c = Plan.Rect(on)
                r = { x = c.x + x0 * c.w, y = c.y + y0 * c.h, w = (x1 - x0) * c.w, h = (y1 - y0) * c.h, on = on }
                break
            end
        end
        if not r then
            islands = islands + 1
            local w = Path.Width(mapID)
            r = { x = 200000 * islands, y = 0, w = w, h = w * 668 / 1002, on = mapID, alone = true }
        end
    end
    rects[mapID] = r
    return r
end
function Plan.Forget() rects, islands = {}, 0 end -- tests

local function Put(mapID, x, y)
    local r = Plan.Rect(mapID)
    return r.x + x * r.w, r.y + y * r.h
end

---------------------------------------------------------------------------
-- What to replay
---------------------------------------------------------------------------

local function AddEvents(out, c, since)
    for _, k in ipairs(c.kl or {}) do
        if k.t and k.x and k.y and k.z and k.t >= since then
            out[#out + 1] = { kind = "kill", t = k.t, z = k.z, x = k.x, y = k.y, n = k.n, key = k.f or k.n, c = k.c,
                tag = k.tag, lv = k.lv, ra = k.ra, gu = k.gu, mk = k.mk, ft = k.ft, hp = k.hp, my = k.my,
                odds = k.odds, av = k.av, pl = k.pl, dur = k.dur, grudge = k.grudge }
        end
    end
    for _, k in ipairs(c.dl or {}) do
        if k.t and k.x and k.y and k.z and k.t >= since then
            out[#out + 1] = { kind = "death", t = k.t, z = k.z, x = k.x, y = k.y, n = k.n, key = k.f or k.n, c = k.c,
                lv = k.lv, ra = k.ra, gu = k.gu, my = k.my, pl = k.pl, dur = k.dur, grudge = k.grudge }
        end
    end
    for _, k in ipairs(c.other or {}) do
        if k.t and k.x and k.y and k.z and k.t >= since then
            out[#out + 1] = { kind = "fall", fell = k.how == "fall", how = k.how, t = k.t, z = k.z, x = k.x, y = k.y,
                cause = k.cause, clv = k.clv, ccl = k.ccl, ct = k.ct, pl = k.pl }
        end
    end
end

-- Backfill richer combat metadata already recorded in db.maps[z].marks (my level,
-- odds, avenge seconds, subzone, mob level/rank, hp) and grudge status for
-- campaigns saved before those fields were copied into c.kl / c.dl / c.other.
local function BackfillMarks(events)
    if not (db and db.maps) then return end
    local getGrudge = ns.Grudge and ns.Grudge.Get
    for _, e in ipairs(events) do
        local zm = db.maps[e.z]
        local marks = zm and zm.marks
        if marks then
            local want = e.kind == "kill" and "kill" or e.kind == "death" and "death" or "other"
            local best, bestDt = nil, 5
            for _, m in ipairs(marks) do
                local mk = m.k or m.kind or (m.cause and "other" or nil)
                if m[3] and (mk == want or (want == "other" and (mk == "other" or mk == "fall" or m.how))) then
                    local dt = abs(m[3] - e.t)
                    if dt < bestDt then best, bestDt = m, dt end
                end
            end
            if best then
                e.my = e.my or best.my
                e.odds = e.odds or best.odds
                e.av = e.av or best.av
                e.pl = e.pl or best.pl
                e.hp = e.hp or best.hp
                e.mk = e.mk or best.mk
                e.ft = e.ft or best.ft
                e.tag = e.tag or best.tag
                e.how = e.how or best.how
                e.clv = e.clv or best.clv
                e.ccl = e.ccl or best.ccl
                e.ct = e.ct or best.ct
                if best.how == "fall" then e.fell = true end
            end
        end
        if not e.grudge and getGrudge and e.key and e.kind ~= "fall" then
            if getGrudge(e.key) then e.grudge = true end
        end
    end
end

-- What you did besides fight players (3.9.0): dungeon runs and their
-- bosses, battleground matches, levels, gear kept on, rolls won, quests
-- turned in. Deeds carry no spot on the map, only a time and the zone
-- (Deeds.lua), so Build puts each where the trail was at that time. A run
-- or a match is an "inside" span: one card for its whole time, in place of
-- a jump in the trail. Peeks (a look through a door) are left out.
local function Own(c)
    if c == db.campaign then return true end
    for _, o in ipairs(db.campaigns or {}) do if o == c then return true end end
    return false
end

local QUALITY = { [0] = "#9d9d9d", "#ffffff", "#1eff00", "#0070dd", "#a335ee", "#ff8000", "#e6cc80", "#00ccff" }
local QHEX = {}
for q, hex in pairs(QUALITY) do QHEX[hex:sub(2)] = q end
Plan.QUALITY = QUALITY

local function ItemName(link)
    return type(link) == "string" and (link:match("%[(.-)%]") or link) or nil
end
Plan.ItemName = ItemName

local function ItemQuality(q, link)
    if type(q) == "number" then return q end
    if type(link) == "string" then
        local iq = link:match("|cnIQ(%d)")
        if iq then return tonumber(iq) end
        local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
        if hex then return QHEX[hex:lower()] end
    end
end
Plan.ItemQuality = ItemQuality

-- Keep replays from being spammed by low-quality greed rolls (vendor BoEs,
-- mats, tokens): saved deeds stay untouched; replays highlight worn gear,
-- Need rolls, Rare+ (q >= 3), and rolls of unknown quality.
local function ShowLoot(e)
    if e.kind ~= "roll" then return true end
    if e.how == "need" or e.worn then return true end
    local q = ItemQuality(e.q, e.link)
    return not q or q >= 3
end
Plan.ShowLoot = ShowLoot

local function AddDeeds(src, t0, t1, list, own)
    local runs = {}
    for _, d in ipairs(list or {}) do
        if type(d) == "table" and d.t and d.t >= t0 and d.t <= t1 then
            local o
            if d.k == "run" and d.kind ~= "peek" then
                o = { kind = "run", t = d.t, stop = math.max(d.t, d.stop or d.t), z = d.z, n = d.name, dg = d.dg,
                    count = d.bosses or 0, last = d.last, deaths = d.deaths or 0, bosses = {} }
                if own and ns.ReplayInside then o.who, o.log = ns.ReplayInside.Log(d.dg, d.t) end
                src.inside[#src.inside + 1] = o
                runs[#runs + 1] = o
            elseif d.k == "lvl" and d.lvl then
                o = { kind = "lvl", t = d.t, z = d.z, lvl = d.lvl }
            elseif d.k == "gear" and d.item then
                o = { kind = "gear", t = d.t, z = d.z, n = ItemName(d.item), link = d.item, q = d.q, slot = d.slot,
                    ilvl = d.ilvl, was = d.oldIlvl, id = d.id }
            elseif d.k == "roll" and d.item then
                o = { kind = "roll", t = d.t, z = d.z, n = ItemName(d.item), link = d.item, roll = d.roll, how = d.kind, dg = d.dg, q = d.q, id = d.id }
            elseif d.k == "quest" then
                o = { kind = "quest", t = d.t, z = d.z, n = d.name, quiet = true }
            end
            if o then src.deeds[#src.deeds + 1] = o end
        end
    end
    -- a boss goes on its run's card, in the order they fell
    for _, d in ipairs(list or {}) do
        if type(d) == "table" and d.k == "boss" and d.t then
            for _, r in ipairs(runs) do
                if d.t >= r.t and d.t <= r.stop + 5 and (not d.dg or d.dg == r.dg) then
                    r.bosses[#r.bosses + 1] = { n = d.name, t = d.t, enc = d.enc }
                    break
                end
            end
        end
    end
end

-- Battleground matches (Battle.lua's store): from entry to the end.
local function AddMatches(src, t0, t1)
    local b = ns.Battle and ns.Battle.Store and ns.Battle.Store()
    for _, m in ipairs(b and b.matches or {}) do
        if type(m) == "table" and m.at and m.at >= t0 and m.at <= t1 then
            local f = ns.Battle.BY and ns.Battle.BY[m.bg]
            local stop = m.over or (m.at + (m.len or 0) + 120)
            local o = { kind = "bg", t = m.at, stop = math.max(m.at, stop), n = f and f.name or "A battleground",
                bg = m.bg, res = m.res, honor = m.honor, score = m.score, len = m.len, m = m }
            src.inside[#src.inside + 1] = o
            src.deeds[#src.deeds + 1] = o
        end
    end
end

-- Runs of one place after each other, when you walked straight back in (or
-- rested at the door: no fight, no quest handed in, no other instance), are
-- one stop (Joe, 2026-12-22: "dungeon-spam"). A visit that only kills bosses
-- the last one left is the same run going on, as a raid's night does; one that
-- kills a boss again is the next lap. The few steps at the door go with it,
-- and are kept in src.errands for the miles you'd gone. A hearth, a repair or
-- any other way further than DOOR yards is shown, at its ordinary pace (Joe,
-- 2026-12-22), and parts them into two stops; the second still goes quicker.
-- A raid's visits are one night, as the campaign's page has them, so an errand
-- halfway doesn't part those.
local JOIN, NIGHT, DOOR = 90 * 60, 4 * 3600, 250
function Plan.Join(src)
    local Places, DL = ns.ReplayPlaces, ns.DungeonLore
    local runs, gone, into = {}, {}, nil
    for _, o in ipairs(src.deeds) do if o.kind == "run" or o.kind == "bg" then runs[#runs + 1] = o end end
    table.sort(runs, function(a, b) return a.t < b.t end)
    local function Quiet(t0, t1)
        for _, e in ipairs(src.events) do if e.t > t0 and e.t < t1 then return false end end
        for _, e in ipairs(src.deeds) do if e.kind == "quest" and e.t > t0 and e.t < t1 then return false end end
        return true
    end
    -- (a ghost's run back from the graveyard is no errand)
    local function Away(t0, t1)
        local x0, y0
        local all = {}
        for _, s in ipairs(src.strokes) do
            if s.k ~= "g" and Plan.Rect(s.z) then
                for _, q in ipairs(s.p) do if q[3] > t0 and q[3] < t1 then all[#all + 1] = { q[3], s.z, q[1], q[2] } end end
            end
        end
        table.sort(all, function(a, b) return a[1] < b[1] end)
        for _, q in ipairs(all) do
            local x, y = Put(q[2], q[3], q[4])
            x0, y0 = x0 or x, y0 or y
            if abs(x - x0) > DOOR or abs(y - y0) > DOOR then return true end
        end
        return false
    end
    local function Name(o, b) return DL and DL.CanonicalBoss and DL.CanonicalBoss(o.dg, o.n, b.n or "?") or b.n end
    for _, o in ipairs(runs) do
        local place = o.dg and Places and Places.BY[o.dg]
        local raid = place and (place.raid or place.ends) and true or false
        if into and o.dg == into.dg and o.kind == "run" and o.t - into.stop <= (raid and NIGHT or JOIN)
            and Quiet(into.stop, o.t) and (raid or not Away(into.stop, o.t)) then
            local lap, again = into.laps[#into.laps], #o.bosses == 0 and #into.bosses == 0
            for _, a in ipairs(lap.bosses) do
                for _, b in ipairs(o.bosses) do again = again or Name(into, a) == Name(o, b) end
            end
            if again and #o.bosses > 0 then
                lap = { t = o.t, stop = o.stop, len = 0, bosses = {}, log = {} }
                into.laps[#into.laps + 1] = lap
            end
            lap.len, lap.stop = lap.len + o.stop - o.t, o.stop
            for _, b in ipairs(o.bosses) do
                lap.bosses[#lap.bosses + 1] = b
                into.bosses[#into.bosses + 1] = b
            end
            local log, more = {}, o.log or {}
            for k, v in pairs(lap.log) do log[k] = v end
            for _, k in ipairs({ "drops", "pulls", "died" }) do
                local all = {}
                for _, v in ipairs(log[k] or {}) do all[#all + 1] = v end
                for _, v in ipairs(more[k] or {}) do all[#all + 1] = k == "died" and v + o.t - lap.t or v end
                log[k] = all
            end
            log.best, log.fastest, log.raid = log.best or more.best, more.fastest, log.raid or more.raid
            lap.log = log
            into.deaths, into.last = (into.deaths or 0) + (o.deaths or 0), o.last or into.last
            into.count = (into.count or 0) + (o.count or 0)
            for i = #src.strokes, 1, -1 do
                local p = src.strokes[i].p
                if #p > 0 and p[1][3] >= into.stop and p[#p][3] <= o.t then
                    src.errands = src.errands or {}
                    src.errands[#src.errands + 1] = table.remove(src.strokes, i)
                end
            end
            into.stop, gone[o] = o.stop, true
        elseif o.kind == "run" and o.dg and Places and Places.BY[o.dg] and #o.bosses > 0 then
            into = o
            local b = {}
            for i, x in ipairs(o.bosses) do b[i] = x end
            o.laps = { { t = o.t, stop = o.stop, len = o.stop - o.t, bosses = b, log = o.log or {} } }
        else
            into = nil
        end
    end
    for _, list in ipairs({ src.deeds, src.inside }) do
        for i = #list, 1, -1 do if gone[list[i]] then table.remove(list, i) end end
    end
end

local function Deeds(src, c, t0, t1)
    if c and c.deeds then -- a campaign that brought its own (sent by a friend)
        AddDeeds(src, t0, t1, c.deeds)
        Plan.Join(src)
        return
    end
    if c and not Own(c) then return end
    AddDeeds(src, t0, t1, ns.Deeds and ns.Deeds.Between and ns.Deeds.Between(t0, t1), true)
    AddMatches(src, t0, t1)
    Plan.Join(src)
end

local function Day(t) return (date("%d %B", t):gsub("^0", "")) end

-- A campaign's own path.
function Plan.FromCampaign(c)
    local src = { strokes = {}, events = {}, deeds = {}, inside = {}, trips = c.trips or {},
        title = "The campaign of " .. Day(c.start), day = Day(c.start) }
    for _, s in ipairs(Path.Read(c)) do
        local p = {}
        for i = 1, #s.pts, 3 do p[#p + 1] = { s.pts[i], s.pts[i + 1], s.pts[i + 2] } end
        src.strokes[#src.strokes + 1] = { z = s.map, k = s.k, p = p }
    end
    AddEvents(src.events, c, 0)
    if Own(c) then BackfillMarks(src.events) end
    Deeds(src, c, c.start or 0, c.stop or time())
    return src
end

-- The last hours, across campaigns, from the trail (24 hours at most).
function Plan.FromRecent(hours)
    local since = time() - hours * 3600
    local src = { strokes = {}, events = {}, deeds = {}, inside = {}, trips = {}, day = Day(time()), recent = true,
        title = hours == 1 and "The last hour" or ("The last %d hours"):format(hours) }
    for mapID, z in pairs(db.maps) do
        for _, list in ipairs({ z.strokes or {}, z.runs or {} }) do
            for _, s in ipairs(list) do
                if s.t >= since and #s >= 2 then
                    local p, n = {}, #s / 2
                    for i = 1, n do
                        local dt = s.ts and (s.ts[i] or s.ts[#s.ts]) or (n > 1 and (s.e - s.t) * (i - 1) / (n - 1) or 0)
                        p[i] = { s[2 * i - 1], s[2 * i], s.t + dt }
                    end
                    src.strokes[#src.strokes + 1] = { z = mapID, k = s.k, p = p }
                end
            end
        end
    end
    local all = { db.campaign }
    for _, c in ipairs(db.campaigns or {}) do all[#all + 1] = c end
    for _, c in ipairs(all) do
        AddEvents(src.events, c, since)
        for _, trip in ipairs(c.trips or {}) do if trip[1] >= since then src.trips[#src.trips + 1] = trip end end
    end
    BackfillMarks(src.events)
    Deeds(src, nil, since, time())
    return src
end

---------------------------------------------------------------------------
-- The trail as a person would draw it
---------------------------------------------------------------------------

-- Milling about on one spot becomes one point (and a pause), small wobbles
-- go, corners are rounded. Times are kept. p: { { x, y, t }, ... } in yards.
function Plan.Clean(p, tol)
    if #p < 3 then return p end
    local a, still = { p[1] }, {}
    for i = 2, #p - 1 do
        local q, l = p[i], a[#a]
        if Dist(q, l) >= tol then
            a[#a + 1] = q
        elseif still[l] then
            l[3] = q[3]
        elseif q[3] - l[3] > 6 and #a > 1 then
            local s = { l[1], l[2], q[3] }
            still[s] = true
            a[#a + 1] = s
        end
    end
    a[#a + 1] = p[#p]
    local n = #a
    local keep, stack = { [1] = true, [n] = true }, { { 1, n } }
    for i = 2, n do if still[a[i]] then keep[i] = true end end
    while #stack > 0 do
        local q = table.remove(stack)
        local A, B = a[q[1]], a[q[2]]
        local dx, dy = B[1] - A[1], B[2] - A[2]
        local l, worst, at = sqrt(dx * dx + dy * dy), tol * 0.8, nil
        for i = q[1] + 1, q[2] - 1 do
            local o = a[i]
            local d = l < 1 and Dist(o, A) or abs((o[1] - A[1]) * dy - (o[2] - A[2]) * dx) / l
            if d > worst then worst, at = d, i end
        end
        if at then
            keep[at] = true
            stack[#stack + 1] = { q[1], at }
            stack[#stack + 1] = { at, q[2] }
        end
    end
    local b = {}
    for i = 1, n do if keep[i] then b[#b + 1] = a[i] end end
    for _ = 1, 2 do
        local c = { b[1] }
        for i = 2, #b do
            local A, B = b[i - 1], b[i]
            if i > 2 then c[#c + 1] = { Mix(A[1], B[1], 0.25), Mix(A[2], B[2], 0.25), Mix(A[3], B[3], 0.25) } end
            if i < #b then c[#c + 1] = { Mix(A[1], B[1], 0.75), Mix(A[2], B[2], 0.75), Mix(A[3], B[3], 0.75) } end
        end
        c[#c + 1] = b[#b]
        b = c
    end
    return b
end

---------------------------------------------------------------------------
-- How you got there
---------------------------------------------------------------------------

-- Zeppelin towers and boat docks, as fractions of their zone.
local TOWERS = { { 1420, 0.615, 0.64 }, { 1411, 0.50, 0.135 }, { 1434, 0.315, 0.29 } }
local DOCKS = { { 1413, 0.637, 0.386 }, { 1434, 0.259, 0.731 }, { 1437, 0.05, 0.60 }, { 1445, 0.715, 0.563 },
    { 1439, 0.325, 0.437 }, { 1438, 0.553, 0.935 } }
local NEAR = 900       -- yards from a tower or dock
local FAR = 2500       -- yards: more than this between strokes is a trip
local HEARTH = 8690

local RIDE = 300       -- seconds: a ride is boarded in the last minutes before the jump and left in the first after

-- The point of p nearest a tower or dock, only among points timed t0..t1: which point, and which tower.
local function Nearest(p, list, late, t0, t1)
    local best, at, which = 1e9, 1, nil
    for i, q in ipairs(p) do
        if q[3] >= t0 and q[3] <= t1 then
            for k, d in ipairs(list) do
                local x, y = Put(d[1], d[2], d[3])
                local v = sqrt((q[1] - x) ^ 2 + (q[2] - y) ^ 2)
                if v < best or (late and v == best) then best, at, which = v, i, k end
            end
        end
    end
    return best, at, which
end

local function Cast(trips, from, to)
    for _, trip in ipairs(trips) do
        if trip[1] >= from - 3 and trip[1] <= to + 3 then return trip[2] end
    end
end

-- Between stroke a and the next, b: what happened. kind is nil for an
-- ordinary join. A ride marks the part of each stroke spent on deck, and
-- which ride it was (deck[3]), so a zeppelin's deck never shows a boat.
-- The inside span (a run or a match) begun in the gap between two strokes.
local function Within(inside, t0, t1)
    for _, r in ipairs(inside or {}) do
        if r.t >= t0 - 30 and r.t <= t1 then return r end
    end
end

-- Trim waiting-at-tower points from a deck span so only the moving over-water
-- departure/arrival stays at deck speed (the wait beforehand zips past).
local function TrimDeck(p, i0, i1, outbound)
    if outbound then
        local k = i1
        while k > i0 do
            local A, B = p[k - 1], p[k]
            local dt = max(0.01, B[3] - A[3])
            if Dist(A, B) / dt < 4 and p[i1][3] - B[3] > 15 then break end
            k = k - 1
        end
        return k, i1
    end
    local k = i0
    while k < i1 do
        local A, B = p[k], p[k + 1]
        local dt = max(0.01, B[3] - A[3])
        if Dist(A, B) / dt < 4 and A[3] - p[i0][3] > 15 then break end
        k = k + 1
    end
    return i0, k
end

-- a break worth a word; a shorter one passes without (Joe, 2026-12-22: five
-- minutes is "too short to report"; the 15 are Claude's)
local LATER = 900
local function Hop(a, b, trips, stay, inside)
    local A, B = a.p[#a.p], b.p[1]
    local h = { A = A, B = B, gap = B[3] - A[3], from = a.z, to = b.z }
    h.inside = Within(inside, A[3], B[3])
    -- the run's or match's card covers the gap; out by hearth is still a jump
    if h.inside and not (Dist(A, B) > FAR and not stay) then return h end
    if Dist(A, B) > FAR and not stay then
        local spell = Cast(trips, A[3], B[3])
        if spell then
            h.kind = spell == HEARTH and "hearth" or "teleport"
        elseif h.gap < 60 then
            for kind, list in pairs({ zeppelin = TOWERS, boat = DOCKS }) do
                -- boarded near the end of a, left near the start of b, at another tower: a stroke
                -- that only passed a tower long before (or after) the jump is no ride
                local da, ia, ka = Nearest(a.p, list, true, A[3] - RIDE, A[3])
                local db_, ib, kb = Nearest(b.p, list, false, B[3], B[3] + RIDE)
                if da < NEAR and db_ < NEAR and ka ~= kb and not h.kind then
                    h.kind = kind
                    local a0, a1 = TrimDeck(a.p, ia, #a.p, true)
                    local b0, b1 = TrimDeck(b.p, 1, ib, false)
                    a.deck, b.deck = { a0, a1, kind }, { b0, b1, kind }
                end
            end
        end
        h.kind = h.kind or "teleport"
    elseif b.k == "g" and Dist(A, B) > 80 then
        h.kind = "spirit"
    elseif h.gap >= LATER and not CITY[b.z] then
        h.kind = "later"
    end
    return h
end
local function Aboard(s, i) return s.deck and i > s.deck[1] and i <= s.deck[2] or false end
Plan.Aboard = Aboard

---------------------------------------------------------------------------
-- The two clocks
---------------------------------------------------------------------------

-- Knots of u and t, both rising. Find(K, v, from, to) reads either way.
local function Find(K, v, from, to)
    local lo, hi = 1, #K
    if v <= K[lo][from] then return K[lo][to] end
    if v >= K[hi][from] then return K[hi][to] end
    while hi - lo > 1 do
        local m = floor((lo + hi) / 2)
        if K[m][from] <= v then lo = m else hi = m end
    end
    local p, q = K[lo], K[hi]
    if q[from] > p[from] then return Mix(p[to], q[to], (v - p[from]) / (q[from] - p[from])) end
    return q[to]
end
function Plan.Time(S, u) return Find(S.K, u, 1, 2) end
function Plan.When(S, t) return Find(S.K, t, 2, 1) end

local LONG = { zeppelin = 3.2, boat = 3.2, spirit = 0.9, later = 1.15 }
-- Repeat zeppelin/boat crossings step down so long multi-continent campaigns
-- don't bog down; teleports and hearths always take their full time (JUMP).
-- Coming back from the dead (Joe, 2026-12-22), by how many graveyards you've
-- seen tonight: your soul's flight and the Spirit Healer's word, the least a
-- ghost's run lasts, and the light as you rise. Each time quicker.
local SPIRIT = { fly = { 2.0, 1.3, 0.95 }, run = { 1.2, 0.8, 0.5 }, rise = { 0.4, 0.25, 0.12 }, soul = 0.6 }
Plan.SPIRIT = SPIRIT
local SEA_SEQ = { 3.2, 2.2, 1.6, 1.3 }
-- A teleport or a hearth is a streak of light (Joe, 2026-12-22): it leaves
-- after `off` seconds, comes down at `land`, and where you've landed gets the rest.
Plan.JUMP = { off = 0.45, land = 1.45, len = 3.7 }
function Plan.Jump(h) return h.kind == "teleport" or h.kind == "hearth" end
local PORT_ORIENT = 1.4 -- open-map breather between back-to-back teleports/hearths
Plan.SEA_SEQ, Plan.PORT_ORIENT = SEA_SEQ, PORT_ORIENT

-- Declarative pacing beats: every moment type's hold, optional impact
-- freeze-frame, ramp in/out, effective speed floors at 1x/2x/4x, curve
-- shape ("flat" | "punch" | "matrix"), and blind pre-impact travel brake
-- { beforeSec, afterSec, curvePow }. Pre-impact lead & rIn are identical
-- across all combat & death outcomes so nothing spoils kill vs death.
local BEATS = {
    kill      = { hold = 1.25, freeze = 0.04, rIn = 0.16, rOut = 0.14, f1 = 1.00, f2 = 1.15, f4 = 1.38, shape = "punch",  lead = { 92, 14, 1.12 } },
    streak    = { hold = 1.55, freeze = 0.22, rIn = 0.16, rOut = 0.13, f1 = 0.92, f2 = 1.00, f4 = 1.16, shape = "punch",  lead = { 92, 14, 1.12 } },
    death     = { hold = 1.70, freeze = 0.12, rIn = 0.16, rOut = 0.14, f1 = 0.94, f2 = 1.08, f4 = 1.28, shape = "punch",  lead = { 92, 14, 1.12 } },
    streakEnd = { hold = 2.15, freeze = 0.30, rIn = 0.16, rOut = 0.14, f1 = 0.86, f2 = 0.95, f4 = 1.10, shape = "punch",  lead = { 92, 14, 1.12 } },
    fall      = { hold = 2.10, freeze = 0.00, rIn = 0.16, rOut = 0.18, f1 = 0.82, f2 = 0.96, f4 = 1.15, shape = "flat",   lead = { 92, 16, 1.12 } },
    -- a dungeon run on its own map: quicker at the quicker speeds, still readable
    inside    = {              freeze = 0.00, rIn = 0.26, rOut = 0.22, f1 = 1.00, f2 = 1.50, f4 = 2.40, shape = "flat" },
    -- a battleground's film: its seconds are Joe's, so 2x is just twice as quick
    match     = {              freeze = 0.00, rIn = 0.26, rOut = 0.22, f1 = 1.00, f2 = 2.00, f4 = 3.20, shape = "flat" },
    milestone = {              freeze = 0.00, rIn = 0.26, rOut = 0.22, f1 = 1.00, f2 = 1.00, f4 = 1.05, shape = "matrix" },
    loot      = { hold = 0.60, freeze = 0.00, rIn = 0.20, rOut = 0.20, f1 = 1.00, f2 = 1.05, f4 = 1.25, shape = "flat" },
    -- your soul's way to the graveyard, and the light that puts you back on your feet
    spirit    = {              freeze = 0.00, rIn = 0.10, rOut = 0.15, f1 = 1.00, f2 = 1.10, f4 = 1.80, shape = "flat" },
    driveby   = { hold = 0.00, freeze = 0.00, rIn = 0.24, rOut = 0.24, f1 = 0.90, f2 = 1.05, f4 = 1.35, shape = "flat" },
    port      = {              freeze = 0.00, rIn = 0.24, rOut = 0.22, f1 = 1.00, f2 = 1.00, f4 = 1.12, shape = "flat" },
    sea       = {              freeze = 0.00, rIn = 0.18, rOut = 0.18, f1 = 1.00, f2 = 1.35, f4 = 1.85, shape = "flat" },
}
Plan.BEATS = BEATS

local function BeatKind(e)
    if e.kind == "kill" then
        local big = (e.run or 0) >= 3 or (e.mk or 0) >= 2 or (e.vk or 0) >= 2
            or e.tag == "avenged" or e.tag == "grudge" or e.ft == "grudge"
            or e.ft == "underdog" or e.ft == "clutch" or e.ft == "outnum"
            or e.ft == "payback" or e.payback
            or (type(e.odds) == "table" and (e.odds[1] or 0) > (e.odds[2] or 1))
        return big and "streak" or "kill"
    end
    if e.kind == "death" then
        local big = (e.ended or 0) >= 3 or (e.vk or 0) > 0 or (e.vd or 0) > 1 or e.camped or e.trade
        return big and "streakEnd" or "death"
    end
    return "fall"
end
Plan.BeatKind = BeatKind

-- 3.10 (Joe 2026-12-18, concept G): an item's hold is short; its toast
-- stays up TOAST_FOR seconds while the clock runs at TOAST_RATE, so it can
-- be read without the map freezing.
local HOLD = { kill = 1.25, death = 1.7, fall = 1.2, lvl = 1.7, gear = 0.6, roll = 0.6 }
Plan.HOLD = HOLD
Plan.TOAST_FOR, Plan.TOAST_RATE = 3.3, 0.35
-- 3.10 (Joe 2026-12-18, concept F): a burst of quests handed in (SPREE.n
-- or more within SPREE.t game seconds and SPREE.yd yards, nothing louder
-- between) is one moment, counted like a combo: a lead-in, each turn-in
-- in its turn (at most SPREE.max counted), the slam, a linger. After it
-- the clock walks the burst's own minutes SPREE.rush times quicker.
local SPREE = { n = 3, t = 300, yd = 600, max = 8, lead = 0.3, step = 0.42, slam = 0.45, linger = 1.15, rush = 4 }
Plan.SPREE = SPREE
-- a run on its dungeon's own map takes as long as its plan
-- (ReplayInside.lua); the card of one without stays longer for each boss it names
local function Hold1(e)
    if e.trip then return e.trip.L end
    if e.film then return e.film.L end
    if e.kind == "run" then return 2.0 + 0.45 * min(5, #e.bosses) end
    if e.dice then return e.dice.L end
    if e.kind == "spree" then return SPREE.lead + SPREE.step * min(#e.quests, SPREE.max) + SPREE.slam + SPREE.linger end
    return HOLD[e.kind] or 0
end
Plan.Hold1 = Hold1

-- Stationary dead air inside a stroke (waiting on a tower, AFK, vending):
-- dt >= 25 s, total move < 6 yd, and speed < 0.25 yd/s on real-sized maps.
local function IsStill(s, t)
    local r = Plan.Rect(s.z)
    if not r or r.w < 800 then return false end
    local p = s.p
    local lo, hi = 1, #p
    while lo < hi do
        local m = math.ceil((lo + hi) / 2)
        if p[m][3] <= t then lo = m else hi = m - 1 end
    end
    if lo >= #p then return false end
    local A, B = p[lo], p[lo + 1]
    local dt = B[3] - A[3]
    if dt < 25 then return false end
    local d = Dist(A, B)
    return d < 6 and d / dt < 0.25
end

-- Effective playback rate at replay second u for a chosen speed (0.5x/1x/2x/4x).
-- 0.5x stays uniform slow-mo; 1x+ ramps smoothly using S.beats and S.whipZones.
local function BeatFloor(b, rate)
    if rate <= 1 then return b.f1 end
    if rate <= 2 then return Mix(b.f1, b.f2, rate - 1) end
    return Mix(b.f2, b.f4, Clamp((rate - 2) / 2, 0, 1))
end

-- Words are read by the wall clock (ReplayRead.lua): through a span of S.holds
-- the replay goes no faster than its words allow, whatever the speed. A stop
-- at a death and a plain flag (q[4]) give way a little to a higher speed: by 2x you've met
-- her before (Joe, 2026-12-28: "lingers too much on 2x", "fine for 1x").
local GIVES = 0.4 -- so much quicker with each doubling
local function Held(S, u, rate, speed)
    for _, q in ipairs(S.holds or {}) do
        if q[1] - 0.1 > u then break end
        local cap = q[3] * (q[4] and speed > 1 and 1 + GIVES * math.log(speed) / math.log(2) or 1)
        if u < q[2] + 0.1 and cap < rate then
            rate = Mix(rate, cap, Ease(Clamp(min(u - q[1] + 0.1, q[2] + 0.1 - u) / 0.1, 0, 1)))
        end
    end
    return rate
end

Plan.Held = Held

function Plan.EffectiveRate(S, u, rate)
    if not S or not S.beats then return rate end
    if rate < 1 then return Held(S, u, rate, rate) end
    local inWhip, activeCreep = false, nil
    for _, z in ipairs(S.whipZones or {}) do
        if u >= z[1] and u <= z[2] then inWhip = true break end
    end
    for _, cr in ipairs(S.creeps or {}) do
        if u >= cr.u0 and u < cr.u1 then activeCreep = cr inWhip = false break end
    end
    local cruise = inWhip and (rate == 1 and 1.40 or rate * 1.14) or rate
    local best = cruise
    -- while a message is up the clock eases off, so it can be read (ReplayVoice.lua)
    for _, q in ipairs(S.reads or {}) do
        if u > q[1] - 0.3 and u < q[2] + 0.3 then
            local cap = q[3]
            if cap < best then best = Mix(best, cap, Ease(min(u - q[1] + 0.3, q[2] + 0.3 - u) / 0.3)) end
        end
    end
    if activeCreep then
        local prog = Clamp((u - activeCreep.u0) / max(0.01, activeCreep.u1 - activeCreep.u0), 0, 1)
        local targetCreep = activeCreep.highStakes and 0.82 or 0.93
        local crRate = Mix(rate, min(rate, targetCreep * min(rate, 1.35)), Ease(prog))
        if crRate < best then best = crRate end
    end
    for _, sp in ipairs(S.beats) do
        local b = BEATS[sp.kind]
        if b then
            local f = 1
            if u >= sp.u0 and u <= sp.u1 then f = 0
            elseif u < sp.u0 and sp.u0 - u < b.rIn then f = Ease((sp.u0 - u) / b.rIn)
            elseif u > sp.u1 and u - sp.u1 < b.rOut then f = Ease((u - sp.u1) / b.rOut) end
            if f < 1 then
                local fl = BeatFloor(b, rate)
                if f == 0 and sp.kind == "match" then return Held(S, u, fl, rate) end -- whatever comes next
                if f == 0 then
                    local age = u - sp.u0
                    local prog = Clamp(age / max(0.1, sp.u1 - sp.u0), 0, 1)
                    if (b.freeze or 0) > 0 and age >= 0.05 and age < 0.05 + b.freeze then
                        fl = 0.24
                    elseif b.shape == "punch" then
                        fl = Mix(fl * 0.82, fl * 1.16, Ease(prog))
                    elseif b.shape == "matrix" and b.f1 < 1 then
                        fl = Mix(fl * 1.04, fl * 0.86, math.sin(prog * math.pi))
                    end
                end
                local r = Mix(fl, cruise, f)
                if r < best then best = r end
            end
        end
    end
    return Held(S, u, best, rate)
end

-- Fold each burst of quests into one spree (concept F). Its quests stay in
-- the list (their seals stay on the ground) but no longer pop on their own.
local function Sprees(S)
    local found, run = {}, {}
    local function Flush()
        if #run >= SPREE.n then
            local f, l = run[1], run[#run]
            local sp = { deed = true, kind = "spree", t = f.t, stop = l.t, z = f.z, px = f.px, py = f.py,
                dx = f.dx, dy = f.dy, quests = run }
            for i, q in ipairs(run) do q.spree, q.nth = sp, i end
            found[#found + 1] = sp
        end
        run = {}
    end
    -- a fight between two quests splits them, like a louder deed
    local function FightBetween(a, b)
        for _, e in ipairs(S.ev) do
            if e.t > a and e.t <= b then return true end
            if e.t > b then break end
        end
    end
    for _, e in ipairs(S.deeds) do
        if e.quiet then
            local f, l = run[1], run[#run]
            if f and (e.t - f.t > SPREE.t or Dist({ e.px, e.py }, { f.px, f.py }) > SPREE.yd or FightBetween(l.t, e.t)) then Flush() end
            run[#run + 1] = e
        else
            Flush()
        end
    end
    Flush()
    for _, sp in ipairs(found) do S.deeds[#S.deeds + 1] = sp end
    table.sort(S.deeds, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return (a.kind == "spree" and 0 or 1) < (b.kind == "spree" and 0 or 1)
    end)
    return found
end
Plan.Sprees = Sprees

-- Won and then worn (art director, concept G): a gear deed for the item a
-- roll just won carries that roll, and shares its toast.
local function Worn(S)
    local last = {}
    for _, e in ipairs(S.deeds) do
        if e.kind == "roll" then
            last[e.id or e.n or e] = e
        elseif e.kind == "gear" then
            local r = last[e.id or e.n or e]
            if r and e.t - r.t <= 900 then e.won, r.worn = r, e end
        end
    end
end

-- The score, the streak, rivalries, trades, camping, guild retaliation, and
-- 3-tier combat pockets — computed before the clock so big moments and
-- dense regions frame and pace cleanly without spoiling outcomes.
local function ScoreEvents(S)
    local k, d, run, fell, pveN, vs = 0, 0, 0, 0, 0, {}
    local lastDeathBy, guilds = {}, {}
    local pockets = {}
    for idx, e in ipairs(S.ev) do
        e.prevRun = run
        local v = e.key and (vs[e.key] or { k = 0, d = 0 })
        if e.key then vs[e.key] = v end
        if e.kind == "kill" then
            k, run = k + 1, run + 1
            if v then
                local prevD = lastDeathBy[e.key]
                if v.d > 0 and (v.k == 0 or (prevD and e.t - prevD.t <= 600)) then e.payback = true end
                v.k = v.k + 1
            end
            if e.gu then
                local gi = guilds[e.gu] or { k = 0, d = 0, names = {} }
                guilds[e.gu] = gi
                if gi.d > 0 and e.n and not gi.names[e.n] then e.guildRetal = "kill" end
                gi.k = gi.k + 1
                if e.n then gi.names[e.n] = true end
            end
        elseif e.kind == "death" then
            d, e.ended, run = d + 1, run, 0
            local prev = S.ev[idx - 1]
            if not e.trade and prev and prev.kind == "kill" and e.t - prev.t <= 12 then
                e.trade = prev.n or "one"
            end
            if v then
                local prevD = lastDeathBy[e.key]
                if prevD and e.t - prevD.t <= 360 and Dist({ prevD.px, prevD.py }, { e.px, e.py }) < 350 then
                    e.camped = true
                end
                lastDeathBy[e.key] = e
                v.d = v.d + 1
            end
            if e.gu then
                local gi = guilds[e.gu] or { k = 0, d = 0, names = {} }
                guilds[e.gu] = gi
                if gi.k > 0 and e.n and not gi.names[e.n] then e.guildRetal = "death" end
                gi.d = gi.d + 1
                if e.n then gi.names[e.n] = true end
            end
        else
            pveN = pveN + 1
            e.pveNth = pveN
            fell = fell + ((e.fell or e.how == "fall") and 1 or 0)
            e.nth = fell
            e.tier = 0
        end
        e.k, e.d, e.run = k, d, run
        if v then e.vk, e.vd = v.k, v.d end
        if type(e.my) == "number" and e.my > 0 and type(e.lv) == "number" and e.lv > 0 then
            e.lvDiff = e.lv - e.my
        end
        if e.kind ~= "fall" then
            local l = pockets[#pockets]
            if l and (e.t - l.t1 <= 450) and Dist({ l.cx, l.cy }, { e.px, e.py }) <= 780 then
                l.ev[#l.ev + 1] = e
                l.t1 = e.t
                l.x0, l.x1 = min(l.x0, e.px), max(l.x1, e.px)
                l.y0, l.y1 = min(l.y0, e.py), max(l.y1, e.py)
                l.cx, l.cy = (l.x0 + l.x1) / 2, (l.y0 + l.y1) / 2
                if e.pl and not l.pl then l.pl = e.pl end
            else
                pockets[#pockets + 1] = { ev = { e }, t0 = e.t, t1 = e.t, x0 = e.px, x1 = e.px, y0 = e.py, y1 = e.py,
                    cx = e.px, cy = e.py, pl = e.pl }
            end
        end
        e.beat = BeatKind(e)
        S.best = max(S.best or 0, run)
    end
    for _, pk in ipairs(pockets) do
        local n = #pk.ev
        pk.tier = n >= 4 and 3 or n >= 2 and 2 or 1
        for idx, e in ipairs(pk.ev) do
            e.pocket, e.tier, e.pocketIdx = pk, pk.tier, idx
        end
    end
    S.pockets = pockets
end

-- Build the declarative speed-ramping beats, action whip zones, and blind
-- pre-impact creep-in spans used by Plan.EffectiveRate during playback.
local function BuildBeats(S, orient)
    for _, pk in ipairs(S.pockets or {}) do
        if pk.ev[1] then
            pk.u0, pk.u1 = pk.ev[1].u, pk.ev[#pk.ev].u1
        end
    end
    local beats, creeps = {}, {}
    for _, e in ipairs(S.ev) do
        beats[#beats + 1] = { u0 = e.u, u1 = e.u1, kind = e.beat or e.kind }
        local cdur = e.kind == "fall" and 2.05 or (e.tier == 3 and 2.25 or e.tier == 2 and 2.05 or 1.95)
        creeps[#creeps + 1] = { u0 = max(0, e.u - cdur), u1 = e.u, ev = e, highStakes = (e.prevRun or 0) >= 3 }
    end
    for _, e in ipairs(S.deeds or {}) do
        if e.kind == "gear" or e.kind == "roll" then
            beats[#beats + 1] = { u0 = e.u, u1 = e.u + (e.dice and e.dice.L or 1.8), kind = "loot" }
        elseif not e.quiet then
            beats[#beats + 1] = { u0 = e.u, u1 = e.u1, kind = e.trip and "inside" or e.film and "match" or "milestone" }
            for _, k in ipairs(e.trip and e.trip.kills or {}) do -- dice inside a run play at their own pace
                if k.dice then beats[#beats + 1] = { u0 = e.u + k.a + k.diceAt, u1 = e.u + k.a + k.diceAt + k.dice.L, kind = "loot" } end
            end
        elseif not e.spree then
            beats[#beats + 1] = { u0 = max(0, e.u - 0.1), u1 = e.u + 1.25, kind = "driveby" }
        end
    end
    for _, h in ipairs(S.hops or {}) do
        if h.kind == "teleport" or h.kind == "hearth" then
            beats[#beats + 1] = { u0 = h.u0, u1 = h.u1, kind = "port" }
        elseif h.kind == "zeppelin" or h.kind == "boat" or h.kind == "later" then
            beats[#beats + 1] = { u0 = h.u0, u1 = h.u1, kind = "sea" }
        elseif h.kind == "spirit" and (h.nth or 9) <= 2 then
            beats[#beats + 1] = { u0 = h.u0, u1 = h.u1, kind = "spirit" }
        end
    end
    for _, z in ipairs(S.rez or {}) do
        if z.nth <= 2 then beats[#beats + 1] = { u0 = z.u, u1 = z.u + 0.5, kind = "spirit" } end
    end
    for _, ob in ipairs(orient or {}) do
        beats[#beats + 1] = { u0 = ob[1], u1 = ob[2], kind = "port" }
    end
    beats[#beats + 1] = { u0 = S.over, u1 = S.len, kind = "milestone" }
    S.beats, S.creeps = beats, creeps

    local pts = {}
    for _, e in ipairs(S.ev) do pts[#pts + 1] = e end
    for _, e in ipairs(S.deeds or {}) do if not e.quiet then pts[#pts + 1] = e end end
    table.sort(pts, function(a, b) return a.u < b.u end)
    local whip = {}
    for _, e in ipairs(pts) do
        local a, b = max(0, e.u - 1.8), (e.u1 or e.u) + 1.8
        local l = whip[#whip]
        if l and a <= l[2] + 1.5 then
            l[2] = max(l[2], b)
        else
            whip[#whip + 1] = { a, b }
        end
    end
    S.whipZones = whip
end

-- src: from FromCampaign / FromRecent. stay: a map to stay on, or nil to
-- follow. Returns the plan, or nil when there's nothing to show.
function Plan.Build(src, stay)
    local S = { src = src, stay = stay, hops = {}, maps = {}, ev = {}, st = {} }
    for _, s in ipairs(src.strokes) do
        if (not stay or s.z == stay) and #s.p > 0 and not EAST[s.z] then
            local p = {}
            for i, q in ipairs(s.p) do
                local x, y = Put(s.z, q[1], q[2])
                p[i] = { x, y, q[3] }
            end
            S.st[#S.st + 1] = { z = s.z, k = s.k, p = p }
        end
    end
    table.sort(S.st, function(a, b) return a.p[1][3] < b.p[1][3] end)
    local steps = 0
    for _, s in ipairs(S.st) do steps = steps + #s.p end
    if steps < 2 then return nil end
    -- a very long evening is drawn with a broader brush
    local broad = Clamp(steps / 1800, 1, 4)
    for _, s in ipairs(S.st) do
        if not CITY[s.z] then s.p = Plan.Clean(s.p, (s.k == "f" and 30 or 16) * broad) end
    end
    for _, e in ipairs(src.events) do
        if (not stay or e.z == stay) and e.t >= S.st[1].p[1][3] - 60 then
            local o = {}
            for k, v in pairs(e) do o[k] = v end
            o.px, o.py = Put(e.z, e.x, e.y)
            S.ev[#S.ev + 1] = o
        end
    end
    table.sort(S.ev, function(a, b) return a.t < b.t end)
    local ev, st = S.ev, S.st
    -- deeds, where the trail was when they happened (a run or match: the
    -- door you went in by, the last step before it)
    S.deeds = {}
    for _, e in ipairs(src.deeds or {}) do
        if (not stay or e.z == stay) and e.t >= S.st[1].p[1][3] - 60 then
            local o = { deed = true }
            for k, v in pairs(e) do o[k] = v end
            if o.kind == "roll" or o.kind == "gear" then o.q = ItemQuality(o.q, o.link) end
            S.deeds[#S.deeds + 1] = o
        end
    end
    table.sort(S.deeds, function(a, b) return a.t < b.t end)
    -- a run on its dungeon's own map shows what its bosses dropped there: a
    -- roll shown there needs no toast at the door
    local met, busy = {}, 0
    for _, r in ipairs(S.deeds) do if r.kind == "run" and #r.bosses > 0 then busy = busy + 1 end end
    for _, r in ipairs(S.deeds) do
        if r.kind == "run" and ns.ReplayInside then
            -- the first look at a place plays in full, shorter on a day of many
            -- dungeons; a place you've already seen this replay goes by quickly
            local was = met[r.dg or 0]
            r.nth, r.again = was and was.laps or 0, false
            for _, b in ipairs(r.bosses) do r.again = r.again or was and was.fell[b.n or "?"] or false end
            r.pace = was and "brief" or busy > 3 and "short" or "full"
            r.lvls = {}
            for _, o in ipairs(S.deeds) do
                if o.kind == "lvl" and o.t >= r.t and o.t <= r.stop then r.lvls[#r.lvls + 1] = o end
            end
            r.trip = ns.ReplayInside.Plan(r) or false
            if r.trip then
                -- (a visit that kills nobody again is the same run going on)
                was = was or { laps = 0, fell = {} }
                if r.again then was.fell = {} end
                was.laps = was.laps + r.trip.laps - (r.nth > 0 and not r.again and 1 or 0)
                for _, b in ipairs(r.bosses) do was.fell[b.n or "?"] = true end
                met[r.dg] = was
            end
            for i = #S.deeds, 1, -1 do
                local o = S.deeds[i]
                if r.trip and o.kind == "roll" and o.dg == r.dg and o.t >= r.t and o.t <= r.stop + 300
                    and r.trip.shown[o.id or 0] then
                    o.gone = true
                elseif r.trip and o.kind == "lvl" and o.t >= r.t and o.t <= r.stop and r.trip.lvls[o.lvl] then
                    o.gone = true
                end
            end
        end
    end
    -- a roll someone else wanted too, in a run that shows no floor of its own:
    -- everyone's dice instead of the toast (ReplayDice.lua)
    for _, r in ipairs(S.deeds) do
        if r.kind == "run" and r.log and ns.ReplayDice then
            for _, o in ipairs(S.deeds) do
                if o.kind == "roll" and not o.gone and o.dg == r.dg and o.t >= r.t and o.t <= r.stop + 300 then
                    o.dice = ns.ReplayDice.Of(r.log.drops, o.id, o.roll) or o.dice
                end
            end
        end
    end
    for i = #S.deeds, 1, -1 do if S.deeds[i].gone then table.remove(S.deeds, i) end end
    -- open as you set out, not on an evening's shopping
    if not stay then
        local first
        local soon = math.min(ev[1] and ev[1].t or 1e12, S.deeds[1] and S.deeds[1].t or 1e12)
        for i, s in ipairs(st) do if #s.p > 4 and not CITY[s.z] then first = i break end end
        while first and first > 2 and not (soon < st[2].p[1][3]) do table.remove(st, 1) first = first - 1 end
    end
    for _, e in ipairs(S.deeds) do
        local q, o = st[1].p[1], nil
        for _, s in ipairs(st) do
            if s.p[1][3] > e.t then break end
            for _, r in ipairs(s.p) do
                if r[3] > e.t then break end
                if r[1] ~= q[1] or r[2] ~= q[2] then o = q end
                q = r
            end
        end
        e.px, e.py = q[1], q[2]
        -- the way the trail ran there: medallions close together fan out along it
        local dx, dy = o and q[1] - o[1] or 1, o and q[2] - o[2] or 0
        local l = sqrt(dx * dx + dy * dy)
        if l < 1e-6 then dx, dy, l = 1, 0, 1 end
        e.dx, e.dy = dx / l, dy / l
    end
    Worn(S)
    for i = #S.deeds, 1, -1 do
        if not ShowLoot(S.deeds[i]) then table.remove(S.deeds, i) end
    end
    local sprees = Sprees(S)
    ScoreEvents(S)
    local singleQuests = {}
    for _, e in ipairs(S.deeds) do
        if e.quiet and not e.spree then singleQuests[#singleQuests + 1] = e end
    end
    -- what stops the clock: fights, and the deeds that aren't quiet
    local stops = {}
    for _, e in ipairs(ev) do stops[#stops + 1] = e end
    for _, e in ipairs(S.deeds) do if not e.quiet then stops[#stops + 1] = e end end
    table.sort(stops, function(a, b) if a.t ~= b.t then return a.t < b.t end return (a.deed and 1 or 0) < (b.deed and 1 or 0) end)
    -- matches one after another, with nothing between them but loot, go
    -- quicker each time (BattleFilm.lua)
    local last, row
    for _, e in ipairs(stops) do
        if e.kind == "bg" and ns.BattleFilm then
            row = last and row + 1 or 1
            e.film = ns.BattleFilm.Cut(e.m or e, row)
            last = e
        elseif last and e.kind ~= "gear" and e.kind ~= "roll" and e.t > last.stop then
            last = nil
        end
    end

    local foot = 0
    for _, s in ipairs(st) do
        if s.k ~= "f" and not CITY[s.z] then foot = foot + s.p[#s.p][3] - s.p[1][3] end
    end
    local fast = Clamp(foot / (stay and 18 or 22), 60, 950)
    local brisk = min(1, 14 / max(1, #ev)) ^ 0.6 -- many fights: each a little quicker
    local fightFloor = 24 / brisk
    local lastFight = ev[#ev] and ev[#ev].t or 1e12

    local K, u = { { 0, st[1].p[1][3] } }, 0
    local near, nearQ = 1, 1 -- first event / single quest that can still slow the clock
    local function Pace(t, top)
        while ev[near] and ev[near].t + 40 < t do near = near + 1 end
        local c = 0
        for i = near, #ev do
            local e = ev[i]
            local lead = BEATS[e.beat] and BEATS[e.beat].lead
            local lb, la, lp = lead and lead[1] or 52, lead and lead[2] or 12, lead and lead[3] or 1.85
            local d = e.t - t
            if d > 130 then break end
            if d <= lb then
                d = d > 0 and d / lb or -d / la
                if d < 1 then c = max(c, Ease(1 - d) ^ lp) end
            end
        end
        local spd = exp(Mix(log(top), log(min(top, fightFloor)), c))
        -- slow-down-drive-by past standalone quest turn-ins without stopping dead
        if #singleQuests > 0 then
            while singleQuests[nearQ] and singleQuests[nearQ].t + 24 < t do nearQ = nearQ + 1 end
            local qc = 0
            for i = nearQ, #singleQuests do
                local d = singleQuests[i].t - t
                if d > 14 then break end
                d = d > 0 and d / 14 or -d / 24
                if d < 1 then qc = max(qc, Ease(1 - d) ^ 1.1) end
            end
            if qc > 0.01 then
                spd = min(spd, exp(Mix(log(top), log(min(top, 42)), qc)))
            end
        end
        return spd
    end
    -- after a spree, its own minutes go by quicker (concept F); while a
    -- loot toast is up, the clock runs slow (concept G), easing back over
    -- its last 0.4 s
    local slowTo = -1
    local function Rush(t)
        for _, sp in ipairs(sprees) do
            if t >= sp.t and t <= sp.stop then return SPREE.rush end
        end
        return 1
    end
    local function NearAction(t)
        for i = near, #ev do
            local d = ev[i].t - t
            if d >= 0 and d < 25 then return true end
            if d >= 25 then break end
        end
        for i = nearQ, #singleQuests do
            local d = abs(singleQuests[i].t - t)
            if d < 15 then return true end
            if singleQuests[i].t - t >= 15 then break end
        end
        return false
    end
    local function Go(a, b, top, s)
        local n = max(1, math.ceil((b - a) / 3))
        local d = (b - a) / n
        for i = 1, n do
            local t = a + d * (i - 0.5)
            local baseTop = (type(top) == "function" and top(t) or top) * Rush(t)
            local spd = (s and not NearAction(t) and IsStill(s, t)) and max(baseTop, 1500) or Pace(t, baseTop)
            local du = d / spd
            if u < slowTo then du = du / Mix(1, Plan.TOAST_RATE, Ease((slowTo - u) / 0.4)) end
            u = u + du
            K[#K + 1] = { u, a + d * i }
        end
    end
    local function Hold(sec, t) u = u + sec K[#K + 1] = { u, t } end
    local nextEv = 1
    local function Fire(untilT, gap)
        while stops[nextEv] and stops[nextEv].t <= untilT do
            local e = stops[nextEv]
            nextEv = nextEv + 1
            local t = K[#K][2]
            -- a deed off the trail (inside a run, between strokes): no
            -- walking pace across the gap, the clock jumps to it
            if e.t > t then if e.deed and gap then Hold(0.12, e.t) else Go(t, e.t, 60) end end
            e.u = u
            local held
            if e.deed then
                held = Hold1(e)
            else
                local b = BEATS[e.beat]
                local scale = (e.beat == "streak" or e.beat == "streakEnd" or e.beat == "fall") and max(0.92, brisk) or brisk
                held = (b and b.hold or HOLD[e.kind] or 0) * scale
            end
            Hold(held, max(t, e.t))
            e.u1 = u
            -- a toast's reading time; skip dragging empty door gaps after in-dungeon rolls
            if (e.kind == "gear" or e.kind == "roll") and not gap then
                slowTo = e.u + Plan.TOAST_FOR
            else
                slowTo = -1
            end
        end
    end
    -- the trips first: a ride is only known once both its strokes have been
    -- looked at, and it sets the pace of each
    for i, s in ipairs(st) do
        if i > 1 then
            local h = Hop(st[i - 1], s, src.trips, stay, src.inside)
            if h.kind then S.hops[#S.hops + 1] = h end
        end
        s.home = not stay and s.p[1][3] > lastFight + 240 -- the quiet way home goes quicker
    end
    local hops = {}
    for _, h in ipairs(S.hops) do hops[h.B] = h end
    local seaCount, lastPortEnd, orient = 0, -99, {}
    local dead = 0       -- graveyards so far
    S.rez = {}           -- where and when you came back: { u, x, y, nth }
    local function Nth(list) return list[Clamp(dead, 1, #list)] end
    for i, s in ipairs(st) do
        local t0, t1 = s.p[1][3], s.p[#s.p][3]
        if i > 1 then
            local h = hops[s.p[1]]
            Fire(t0, true)
            if h then
                local isPort = h.kind == "teleport" or h.kind == "hearth"
                if isPort and u - lastPortEnd < PORT_ORIENT then
                    local ob0 = u
                    Hold(PORT_ORIENT - (u - lastPortEnd), K[#K][2])
                    orient[#orient + 1] = { ob0, u }
                end
                local from = u
                local dur = isPort and Plan.JUMP.len or LONG[h.kind]
                if h.kind == "zeppelin" or h.kind == "boat" then
                    seaCount = seaCount + 1
                    dur = SEA_SEQ[min(seaCount, #SEA_SEQ)]
                elseif h.kind == "spirit" then
                    dead = dead + 1
                    h.nth, dur = dead, Nth(SPIRIT.fly)
                end
                Hold(dur, max(t0, K[#K][2]))
                h.u0, h.u1 = from, u
                if isPort then lastPortEnd = u end
            else
                local gap = t0 - st[i - 1].p[#st[i - 1].p][3]
                if gap >= 15 then
                    Hold(Clamp(gap / 300, 0, 0.12), max(t0, K[#K][2]))
                end
            end
        end
        local flSpd = s.home and Clamp(fast * 0.55, 95, 135) or Clamp(fast * 0.38, 60, 112)
        local top = s.k == "f" and flSpd or CITY[s.z] and 1500 or fast * (s.home and 3 or 1)
        if s.deck then
            local r0, r1, usual = s.p[s.deck[1]][3], s.p[s.deck[2]][3], top
            top = function(t) return t >= r0 and t <= r1 and 90 or usual end
        end
        local t = max(t0, K[#K][2])
        if i > 1 and st[i - 1].k == "g" and s.k ~= "g" then
            S.rez[#S.rez + 1] = { u = u, x = s.p[1][1], y = s.p[1][2], nth = max(1, dead) }
            Hold(Nth(SPIRIT.rise), t)
        end
        local k0, u0, ev0 = #K, u, nextEv
        while stops[nextEv] and stops[nextEv].t <= t1 do
            local e = stops[nextEv]
            if e.t > t then Go(t, e.t, top, s) end
            Fire(e.t)
            t = max(t, e.t)
        end
        if t1 > t then Go(t, t1, top, s) end
        -- a ghost's run lasts long enough to be seen (nothing stops the clock on one)
        if s.k == "g" and nextEv == ev0 and u > u0 then
            local d = 0
            for j = 2, #s.p do d = d + Dist(s.p[j], s.p[j - 1]) end
            local want = min(Nth(SPIRIT.run), d / 900)
            if u - u0 < want then
                local x = want / (u - u0)
                for j = k0 + 1, #K do K[j][1] = u0 + (K[j][1] - u0) * x end
                u = u0 + want
            end
        end
    end
    Fire(1e12, true)
    S.over = u               -- the story ends; the end card follows
    Hold(3.2, K[#K][2])
    S.K, S.len = K, u
    -- a spree's quests land one by one during its hold, so each seal
    -- drops as its "?" is counted
    for _, sp in ipairs(sprees) do
        for i, q in ipairs(sp.quests) do
            q.u = sp.u + SPREE.lead + SPREE.step * (min(i, SPREE.max) - 1)
            q.u1 = q.u
        end
    end
    for _, e in ipairs(S.deeds) do
        if not e.u then e.u = Plan.When(S, e.t) e.u1 = e.u end
    end
    BuildBeats(S, orient)

    -- how far you'd gone by each moment, on foot and by air or sea
    local gone, walked, rode, all = {}, 0, 0, {}
    for _, s in ipairs(st) do all[#all + 1] = s end
    for _, s in ipairs(src.errands or {}) do -- between two runs shown as one stop
        if (not stay or s.z == stay) and #s.p > 1 and not EAST[s.z] then
            local p = {}
            for i, q in ipairs(s.p) do
                local x, y = Put(s.z, q[1], q[2])
                p[i] = { x, y, q[3] }
            end
            all[#all + 1] = { k = s.k, p = p }
        end
    end
    table.sort(all, function(a, b) return a.p[1][3] < b.p[1][3] end)
    for _, s in ipairs(all) do
        for i = 2, #s.p do
            local far = Dist(s.p[i - 1], s.p[i])
            if far < 600 then
                if s.k == "f" or Aboard(s, i) then rode = rode + far elseif s.k ~= "g" then walked = walked + far end
            end
            gone[#gone + 1] = { s.p[i][3], walked, rode }
        end
    end
    if #gone == 0 then gone[1] = { st[1].p[1][3], 0, 0 } end
    S.gone = gone

    -- which zone's map is open: ones you only clip don't count (except a teleport landing)
    local hot, portTo = {}, {}
    for _, e in ipairs(ev) do hot[e.z] = true end
    for _, h in ipairs(S.hops) do if h.kind == "teleport" or h.kind == "hearth" then portTo[h.to] = true end end
    for _, s in ipairs(st) do
        local long = s.p[#s.p][3] - s.p[1][3] >= 60
        if (long or stay or hot[s.z] or portTo[s.z]) and (not S.maps[1] or S.maps[#S.maps].z ~= s.z) then
            S.maps[#S.maps + 1] = { z = s.z, t = s.p[1][3] }
        end
    end
    if not S.maps[1] then S.maps[1] = { z = st[1].z, t = st[1].p[1][3] } end
    for _, m in ipairs(S.maps) do m.u = Plan.When(S, m.t) end
    S.maps[1].u = 0

    Plan.Film(S)
    S.wide = Plan.RouteView(S)
    return S
end

function Plan.MapAt(S, u)
    local m = 1
    for i = 2, #S.maps do if S.maps[i].u <= u then m = i else break end end
    return S.maps[m], S.maps[m - 1]
end

function Plan.Gone(S, t) return Find(S.gone, t, 1, 2), Find(S.gone, t, 1, 3) end

---------------------------------------------------------------------------
-- Where you are
---------------------------------------------------------------------------

local function Search(list, key, t)
    local lo, hi = 1, #list
    while lo < hi do
        local m = math.ceil((lo + hi) / 2)
        if key(list[m]) <= t then lo = m else hi = m - 1 end
    end
    return lo
end
local function Start(s) return s.p[1][3] end
local function Stamp(q) return q[3] end

-- out: x, y, a (heading, 0 east, clockwise on screen), and one of h (a trip
-- under way, f its progress) or s (the stroke being walked; deck on a ride).
-- how far above the straight way a jump is, g of the way along
function Plan.Arc(h, g) return math.sin(g * math.pi) * Dist(h.A, h.B) * 0.13 end

function Plan.You(S, u, out)
    out = out or {}
    local t = Plan.Time(S, u)
    out.t, out.h, out.s, out.f, out.deck, out.fly = t, nil, nil, nil, nil, nil
    for _, h in ipairs(S.hops) do
        if u >= h.u0 and u < h.u1 then
            local f, A, B = (u - h.u0) / (h.u1 - h.u0), h.A, h.B
            out.h, out.f = h, f
            if h.kind == "zeppelin" or h.kind == "boat" or h.kind == "spirit" then
                -- (a soul is quick: the rest of its time is the Spirit Healer's)
                local e = Ease(h.kind == "spirit" and (u - h.u0) / SPIRIT.soul or f)
                out.x, out.y, out.a = Mix(A[1], B[1], e), Mix(A[2], B[2], e), atan2(B[2] - A[2], B[1] - A[1])
            elseif Plan.Jump(h) then
                -- flown in a low arc; fly goes from 0 to 1, and stays 1 once you've landed
                local J = Plan.JUMP
                local g = Ease((u - h.u0 - J.off) / (J.land - J.off))
                out.fly, out.x, out.y, out.a = g, Mix(A[1], B[1], g), Mix(A[2], B[2], g) - Plan.Arc(h, g), -1.57
            else
                local q = f < 0.5 and A or B
                out.x, out.y, out.a = q[1], q[2], -1.57
            end
            return out
        end
    end
    local s = S.st[Search(S.st, Start, t)]
    local p = s.p
    out.s = s
    local i = Search(p, Stamp, t)
    if i >= #p then
        local q, o = p[#p], p[#p - 1] or p[#p]
        out.x, out.y, out.a, out.deck = q[1], q[2], atan2(q[2] - o[2], q[1] - o[1]), Aboard(s, #p)
        return out
    end
    local A, B = p[i], p[i + 1]
    local f = Clamp((t - A[3]) / max(0.01, B[3] - A[3]), 0, 1)
    out.x, out.y, out.a = Mix(A[1], B[1], f), Mix(A[2], B[2], f), atan2(B[2] - A[2], B[1] - A[1])
    out.deck = Aboard(s, i + 1)
    return out
end

---------------------------------------------------------------------------
-- The camera
---------------------------------------------------------------------------

-- Its whole path is planned, then smoothed forwards and backwards in time,
-- so it's already moving when something happens and never chases. It frames
-- where you've just been and where you're about to go; fights close together
-- are one shot; a teleport is flown in one too, coming in close as it lands.
local STEP = 0.1
Plan.STEP = STEP

local function Blur(a, sec)
    local n, r = #a, math.ceil(sec * 3 / STEP)
    local w, out = {}, {}
    for j = 0, r do w[j] = exp(-0.5 * (j * STEP / sec) ^ 2) end
    for i = 1, n do
        local s, c = 0, 0
        for j = max(1, i - r), min(n, i + r) do
            local k = w[abs(j - i)]
            s, c = s + a[j] * k, c + k
        end
        out[i] = s / c
    end
    return out
end

function Plan.Film(S)
    local n = math.ceil(S.len / STEP) + 2
    local P, X, Y, Z, F, INSHOT = {}, {}, {}, {}, {}, {}
    for i = 1, n do P[i] = Plan.You(S, (i - 1) * STEP) end
    -- a deed's card: the camera comes in on the spot and holds there (no
    -- letterbox; that's for fights)
    local looks = {}
    for _, e in ipairs(S.deeds or {}) do
        if e.kind == "spree" then
            looks[#looks + 1] = { a = e.u - 0.75, b = e.u1, x = e.px, y = e.py - 60, w = 1100 }
        elseif not e.quiet then
            looks[#looks + 1] = { a = e.u - 0.9, b = e.u1, x = e.px, y = e.py, w = (e.kind == "run" or e.kind == "bg") and 1300 or 1800 }
        end
    end
    local stay = S.stay and Plan.Rect(S.stay)
    local pockets = S.pockets or {}
    local lk = 1
    for i = 1, n do
        local u, p = (i - 1) * STEP, P[i]
        local x0, x1, y0, y1 = p.x, p.x, p.y, p.y
        for j = max(1, i - 10), min(n, i + 28) do
            local q = P[j]
            x0, x1, y0, y1 = min(x0, q.x), max(x1, q.x), min(y0, q.y), max(y1, q.y)
        end
        local base = 2600
        if p.h and (p.h.kind == "zeppelin" or p.h.kind == "boat") then base = 12000
        elseif p.fly then base = p.fly < 1 and 7000 or 3000 -- close in where you've landed
        elseif p.deck or (p.s and p.s.k == "f") then base = 6500
        elseif p.s and CITY[p.s.z] then base = 950 end
        local w = max(x1 - x0, (y1 - y0) * 1.5) * 1.45 + base
        local x, y = Mix((x0 + x1) / 2, p.x, 0.35), Mix((y0 + y1) / 2, p.y, 0.35)
        local fBar, inS = 0, 0

        -- 3-tier combat pocket framing (Skirmish tier 2 / Warzone tier 3)
        local activePocket
        for _, pk in ipairs(pockets) do
            if pk.tier >= 2 and pk.u0 and u >= pk.u0 - 2.3 and u <= pk.u1 + 1.8
                and Dist({ p.x, p.y }, { pk.cx, pk.cy }) < 950 then
                activePocket = pk
                break
            end
        end
        if activePocket then
            local spanW = max(activePocket.x1 - activePocket.x0, (activePocket.y1 - activePocket.y0) * 1.5) * 1.65
            local targetW = activePocket.tier == 3 and Clamp(spanW + 1250, 1550, 2050) or Clamp(spanW + 1150, 1280, 1750)
            w = min(w, targetW)
            x, y = Mix(activePocket.cx, p.x, 0.55), Mix(activePocket.cy, p.y, 0.55)
            fBar = activePocket.tier == 3 and 0.65 or 0.78
            inS = 0.7
        end

        -- Per-event progressive blind creep-in (PvP + PvE setup -> subversion)
        local bestEv, bestScore = nil, -1
        for _, e in ipairs(S.ev) do
            if e.kind == "fall" then
                if u >= e.u - 2.05 and u <= (e.u1 or e.u) + 1.1 then
                    local sc = u <= (e.u1 or e.u) and 2 or 1
                    if sc >= bestScore then bestScore, bestEv = sc, e end
                end
            else
                local creep = e.tier == 3 and 2.25 or e.tier == 2 and 2.05 or 1.95
                local tail = e.kind == "death" and 1.55 or 1.15
                if u >= e.u - creep and u <= (e.u1 or e.u) + tail then
                    local sc = u <= (e.u1 or e.u) and 2 or 1
                    if sc >= bestScore then bestScore, bestEv = sc, e end
                end
            end
        end

        if bestEv then
            local eU1 = bestEv.u1 or bestEv.u
            if bestEv.kind == "fall" then
                local creep, tightW = 2.05, 1220
                if u < bestEv.u then
                    local prog = Clamp((u - (bestEv.u - creep)) / creep, 0, 1)
                    local g = prog * prog * (2 - prog)
                    w = exp(Mix(log(min(w, 2500)), log(tightW), g))
                    x, y = Mix(x, Mix(bestEv.px, p.x, 0.62), g), Mix(y, Mix(bestEv.py, p.y, 0.62), g)
                    fBar = max(fBar, 0.56 * Ease(prog * 1.15))
                    inS = max(inS, min(1, prog * 1.25))
                else
                    local after = u > eU1 and Clamp((u - eU1) / 1.1, 0, 1) or 0
                    w = exp(Mix(log(tightW), log(min(w, 2400)), Ease(after)))
                    x, y = Mix(bestEv.px, p.x, 0.38), Mix(bestEv.py, p.y, 0.38)
                    fBar = 0 -- cinema bars snap back open -> comedic subversion
                    inS = max(inS, 1 - after)
                end
            else
                local creep = bestEv.tier == 3 and 2.25 or bestEv.tier == 2 and 2.05 or 1.95
                local tightW = bestEv.tier == 1 and 1340 or bestEv.tier == 2 and ((bestEv.pocketIdx or 1) > 1 and 980 or 1100) or 1000
                local highStakes = (bestEv.prevRun or 0) >= 3
                if highStakes then tightW = tightW * 0.89 end
                local barTarget = bestEv.tier == 1 and 0.56 or (highStakes and 1.20 or bestEv.tier == 3 and 1.0 or 0.88)
                if u < bestEv.u then
                    local prog = Clamp((u - (bestEv.u - creep)) / creep, 0, 1)
                    local g = prog * prog * (2 - prog)
                    local startW = activePocket and w or min(w, bestEv.tier == 1 and 2500 or 2200)
                    w = exp(Mix(log(startW), log(tightW), g))
                    x, y = Mix(x, Mix(bestEv.px, p.x, 0.62), g), Mix(y, Mix(bestEv.py, p.y, 0.62), g)
                    fBar = max(fBar, barTarget * Ease(prog * 1.15))
                    inS = max(inS, prog)
                else
                    local tail = bestEv.kind == "death" and 1.55 or 1.15
                    local after = u > eU1 and Clamp((u - eU1) / tail, 0, 1) or 0
                    local outW = activePocket and w or min(w, 2200)
                    w = exp(Mix(log(tightW), log(outW), Ease(after)))
                    x, y = Mix(bestEv.px, p.x, 0.45), Mix(bestEv.py, p.y, 0.45)
                    fBar = max(fBar, barTarget * (1 - Ease(after) * 0.85))
                    inS = max(inS, 1 - after)
                end
            end
        elseif not activePocket then
            while looks[lk] and looks[lk].b < u do lk = lk + 1 end
            local o = looks[lk]
            if o and u >= o.a then x, y, w = o.x, o.y, o.w end
        end

        if stay then
            w = min(w, stay.w * 0.94)
            x, y = Clamp(x, stay.x + w / 2, stay.x + stay.w - w / 2), Clamp(y, stay.y + w / 3, stay.y + stay.h - w / 3)
        end
        X[i], Y[i], Z[i], F[i], INSHOT[i] = x, y, log(Clamp(w, 880, 30000)), fBar, inS
    end
    X, Y = Blur(X, 0.65), Blur(Y, 0.65)
    local calm, near = Blur(Z, 4.5), Blur(Z, 0.75)
    local need = {}
    for i = 1, n do
        local calmW = 0.35 * (1 - INSHOT[i])
        local z = Mix(near[i], max(near[i], calm[i]), calmW)
        local panW = i > 1 and (sqrt((X[i] - X[i - 1]) ^ 2 + (Y[i] - Y[i - 1]) ^ 2) / STEP / 0.42) or 1
        need[i] = max(z, log(max(1, abs(P[i].x - X[i]) * 2.7, abs(P[i].y - Y[i]) * 4.2, panW)))
    end
    local wide = {}
    for i = 1, n do
        local m, rad = need[i], INSHOT[i] > 0.5 and 3 or 4
        for j = max(1, i - rad), min(n, i + rad) do m = max(m, need[j]) end
        wide[i] = m
    end
    Z = Blur(wide, 0.52)
    if stay then
        local top = log(stay.w * 0.97)
        for i = 1, n do Z[i] = min(Z[i], top) end
        Z = Blur(Z, 0.3)
        for i = 1, n do
            local w = exp(Z[i])
            X[i] = Clamp(X[i], stay.x + w / 2, stay.x + stay.w - w / 2)
            Y[i] = Clamp(Y[i], stay.y + w / 3, stay.y + stay.h - w / 3)
        end
        X, Y = Blur(X, 0.4), Blur(Y, 0.4)
    end
    S.cam = { x = X, y = Y, z = Z, f = Blur(F, 0.24), n = n }
end

-- The view at u: the middle (x, y), the width in yards, and how much of a
-- fight it is (0 to 1).
-- 3.10 (Joe 2026-12-18 05:21Z, the short ending): when the story ends the
-- camera pulls out, in END_PULL seconds (Joe: 2-3 s), to the whole day's route (only as
-- wide as the route needs, never narrower than where it was) while the
-- totals land. Gone: holding on the last shot under the end card. A day
-- that crossed the sea is framed on the continent it ends on.
Plan.END_PULL = 3.0
local function RouteView(S)
    -- the continent you end on: a day that crossed the sea is framed where it ends
    local last = S.st[#S.st]
    if not last then return end
    local on = Plan.Rect(last.z).on
    local x0, y0, x1, y1 = 1e12, 1e12, -1e12, -1e12
    for _, s in ipairs(S.st) do
        if Plan.Rect(s.z).on == on then for _, q in ipairs(s.p) do
            x0, y0, x1, y1 = min(x0, q[1]), min(y0, q[2]), max(x1, q[1]), max(y1, q[2])
        end end
    end
    if x1 < x0 then return end
    local w = Clamp(max(x1 - x0, (y1 - y0) * 1.5) * 1.25 + 1200, 2600, 70000)
    local v = { x = (x0 + x1) / 2, y = (y0 + y1) / 2, w = w }
    local stay = S.stay and Plan.Rect(S.stay)
    if stay then
        v.w = min(v.w, stay.w * 0.94)
        v.x, v.y = Clamp(v.x, stay.x + v.w / 2, stay.x + stay.w - v.w / 2), Clamp(v.y, stay.y + v.w / 3, stay.y + stay.h - v.w / 3)
    end
    return v
end
Plan.RouteView = RouteView

local function Shot0(S, u)
    local c = S.cam
    local i = Clamp(u / STEP + 1, 1, c.n - 0.001)
    local a = floor(i)
    local b, f = a + 1, i - a
    return Mix(c.x[a], c.x[b], f), Mix(c.y[a], c.y[b], f), exp(Mix(c.z[a], c.z[b], f)), Mix(c.f[a], c.f[b], f)
end

function Plan.Shot(S, u)
    local v = S.over and u > S.over and S.wide
    if not v then return Shot0(S, u) end
    local x0, y0, w0, f0 = Shot0(S, u) -- from where the camera would be, so it never jolts
    -- (smoother than Ease: no kick as it starts or stops)
    local x = Clamp((u - S.over) / Plan.END_PULL, 0, 1)
    local g = x * x * x * (x * (x * 6 - 15) + 10)
    local w = max(v.w, w0)
    local wg = exp(Mix(log(w0), log(w), g))
    -- the middle moves only as fast as the view widens, so you stay in it
    local m = w > w0 + 1 and (wg - w0) / (w - w0) or g
    return Mix(x0, v.x, m), Mix(y0, v.y, m), wg, f0 * (1 - g)
end

---------------------------------------------------------------------------
-- Names
---------------------------------------------------------------------------

-- Everyone you'd killed or been killed by at u, the latest first:
-- { n, c (class), lv, ra, gu (the latest seen), k, d, u }. Kills the game gave no name for share a line.
function Plan.Names(S, u)
    local list, by = {}, {}
    for _, e in ipairs(S.ev) do
        if e.u > u then break end
        if e.kind ~= "fall" then
            local key = e.key or "?"
            local v = by[key]
            if v then
                for i, o in ipairs(list) do if o == v then table.remove(list, i) break end end
            else
                v = { n = e.n or "Unnamed", unnamed = not e.n, k = 0, d = 0 }
                by[key] = v
            end
            v.c = e.c or v.c
            v.lv, v.ra, v.gu = e.lv or v.lv, e.ra or v.ra, e.gu or v.gu
            if e.grudge or e.tag == "grudge" or e.ft == "grudge" then v.grudge = true end
            if e.kind == "kill" then v.k = v.k + 1 else v.d = v.d + 1 end
            v.u = e.u
            table.insert(list, 1, v)
        end
    end
    return list
end
