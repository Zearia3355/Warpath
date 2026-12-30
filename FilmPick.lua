-- Warpath: FilmPick
-- Your film's editor (docs/how-it-works.md, "Your film"): every moment the
-- save holds, in order, and the scenes worth showing. No hand in it: every
-- scene comes out of these rules, for any character. FilmPlan.lua lays the
-- scenes out in time.
local ADDON, ns = ...
local P = {}
ns.FilmPick = P
local max, min, floor, abs = math.max, math.min, math.floor, math.abs

-- where a dungeon's door is, for the map (zone, x, y): Atlas.lua's, and the ones it hasn't got
P.DOOR = { [289] = { 1422, .697, .732 }, [329] = { 1423, .313, .157 }, [229] = { 1428, .295, .384 }, [230] = { 1428, -.12, .55 },
    [429] = { 1444, .592, .451 }, [209] = { 1446, .387, .200 }, [109] = { 1435, .699, .535 }, [70] = { 1418, .446, .121 },
    [2981] = { 2482, .55, .30 }, [3052] = { 1452, .60, .75 }, [189] = { 1420, .85, .32 }, [2959] = { 1416, .2, .72 },
    [3001] = { 1449, .36, .30 }, [2994] = { 1445, .77, .18 }, [2974] = { 1447, .30, .38 }, [2999] = { 1420, .62, .66 }, [2998] = { 1437, .37, .50 } }
P.RAID = { [2981] = true, [3052] = true }
local CITY = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true, [2652] = true }

-- A place the journal shows as two (the Lower and the Upper Spire) is two here as well: the same door, each with
-- its own count. Its runs carry the half's ID (229.1), and P.Raw gives the game's one back.
local HALVES = ns.DungeonLore.HALVES
function P.Raw(dg) return floor(dg) end
local function Of(dg, half) return HALVES[dg] and HALVES[dg][half or 1] or dg end
local function Names(l) local o = {} for i, b in ipairs(l) do o[i] = b.name end return o end

ns.OnBind(function()
    for id, d in pairs(ns.Atlas and ns.Atlas.DOORS or {}) do if not P.DOOR[id] then P.DOOR[id] = d end end
    for id, two in pairs(HALVES) do for _, h in ipairs(two) do P.DOOR[h] = P.DOOR[id] end end
end)

-- Fights off the maps' marks, runs off the life's list, rolls you won.
local function Moments(db)
    local E, at = {}, {}
    for id, m in pairs(db.maps or {}) do
        for _, k in ipairs(m.marks or {}) do
            if k[4] == "kill" or k[4] == "death" then
                local key = k[3] .. k[4] .. id
                local old = at[key]
                if old then old.x2 = (old.x2 or 1) + 1
                else
                    local e = { t = k[3], z = id, x = k[1], y = k[2], kind = k[4], n = k.n or k.kn, c = k.c or k.kc, pvp = k[4] == "kill" or k.pvp or k.kn ~= nil }
                    at[key] = e
                    E[#E + 1] = e
                end
            end
        end
    end
    local runs = {}
    -- The Dungeon Journal can log two copies as one run, and the life's list took some in that way before 3.10.6
    -- (Joe's 2h 16m Upper Spire): where its log, cut right, has two or more runs in one, those are shown instead.
    local cut = ns.OldJournal and ns.OldJournal.Read and ns.OldJournal.Read() or {}
    for i = 1, ns.Life.Runs() do
        local r = ns.Life.Run(i)
        local parts = {}
        if r and r.journal and r.dg and r.t then
            for _, o in ipairs(cut) do if o.id == r.dg and o.go >= r.t - 60 and o.go < r.t + (r.len or 0) then parts[#parts + 1] = o end end
        end
        if #parts > 1 then
            for _, o in ipairs(parts) do
                local key = r.dg .. ":" .. o.go
                if not runs[key] then
                    runs[key] = true
                    E[#E + 1] = { t = o.go, kind = "run", dg = Of(r.dg, HALVES[r.dg] and ns.DungeonLore.RunHalf(r.dg, Names(o.bosses))), bosses = #o.bosses, mobs = o.kills, deaths = o.deaths, len = max(o.fight - o.go, 60), clear = o.clear }
                end
            end
            r = nil
        end
        local key = r and r.dg and r.t and r.dg .. ":" .. r.t
        if key and not runs[key] then
            runs[key] = true
            E[#E + 1] = { t = r.t, kind = "run", dg = Of(r.dg, r.half), bosses = r.bosses or 0, mobs = r.kills or 0, deaths = r.deaths or 0, len = max(r.len or 0, 60), clear = r.clear }
        end
    end
    for _, d in ipairs(db.deeds or {}) do
        if d.k == "roll" and d.item and d.roll then E[#E + 1] = { t = d.t, kind = "roll", dg = d.dg, roll = d.roll } end
    end
    return E
end

-- Where you were at a time, off the campaigns' paths: a list for each map, in time order.
local function Paths(db)
    local by = {}
    for _, c in ipairs(db.campaigns or {}) do
        for _, rec in ipairs(ns.Path.Has(c) and c.path or {}) do
            local s = ns.Path.Unpack(rec, c.start)
            if s then
                local l = by[s.map]
                if not l then l = {} by[s.map] = l end
                for i = 1, #s.pts, 3 do l[#l + 1] = { s.pts[i + 2], s.pts[i], s.pts[i + 1] } end
            end
        end
    end
    for _, l in pairs(by) do table.sort(l, function(a, b) return a[1] < b[1] end) end
    return by
end
local function Nearest(l, t)
    if not l or not l[1] then return end
    local a, b = 1, #l
    while a < b do
        local m = floor((a + b) / 2)
        if l[m][1] < t then a = m + 1 else b = m end
    end
    local p, q = l[a], l[a - 1]
    if q and t - q[1] <= abs(p[1] - t) then p = q end
    return p, abs(p[1] - t)
end

-- Every moment, in order: the fights, runs and rolls, your quests and levels
-- placed where you were, and each land the first time you're seen in it.
function P.All(db)
    local E, paths = Moments(db), Paths(db)
    local near = {} -- the fights on each map, for when no path was kept
    for _, e in ipairs(E) do
        if e.z then
            near[e.z] = near[e.z] or {}
            table.insert(near[e.z], { e.t, e.x, e.y })
        end
    end
    for _, l in pairs(near) do table.sort(l, function(a, b) return a[1] < b[1] end) end
    local function Where(t, z)
        local p, d = Nearest(paths[z], t)
        if p and d < 1800 then return p[2], p[3] end
        p, d = Nearest(near[z], t)
        if p and d < 7200 then return p[2], p[3] end
        return 0.5, 0.5
    end
    local M = {}
    for _, d in ipairs(db.deeds or {}) do
        local z = d.z
        if (d.k == "quest" or d.k == "lvl") and z then
            local x, y = d.x, d.y
            if not x or not y then x, y = Where(d.t, z) end
            M[#M + 1] = { t = d.t, kind = d.k == "lvl" and "level" or "quest", z = z, x = x, y = y, n = d.name, lvl = d.lvl, city = CITY[z] }
        elseif d.k == "run" and d.kind == "run" then
            local have
            for _, e in ipairs(E) do if e.kind == "run" and P.Raw(e.dg) == d.dg and abs(e.t - d.t) < 900 then have = true e.stop, e.deed = d.stop, d end end
            if not have then -- a run the life's list hasn't got
                local names = {}
                for _, b in ipairs(HALVES[d.dg] and db.deeds or {}) do
                    if b.k == "boss" and b.dg == d.dg and b.t >= d.t and b.t <= (d.stop or d.t) then names[#names + 1] = b.name end
                end
                M[#M + 1] = { t = d.t, kind = "run", dg = Of(d.dg, HALVES[d.dg] and ns.DungeonLore.RunHalf(d.dg, names)), bosses = d.bosses or 0, mobs = d.kills or 0, deaths = d.deaths or 0, len = max((d.stop or d.t) - d.t, 60), stop = d.stop, deed = d }
            end
        end
    end
    for _, e in ipairs(M) do E[#E + 1] = e end
    local first = {}
    local function Seen(z, t, x, y)
        if not z or CITY[z] or first[z] and t >= first[z].t then return end
        local i = C_Map.GetMapInfo(z)
        if i and i.mapType == 3 then first[z] = { t = t, x = x, y = y } end
    end
    for _, e in ipairs(E) do
        local d = e.dg and P.DOOR[e.dg]
        if d then Seen(d[1], e.t, d[2], d[3]) elseif e.z then Seen(e.z, e.t, e.x, e.y) end
    end
    for z, l in pairs(paths) do if l[1] then Seen(z, l[1][1], l[1][2], l[1][3]) end end
    for z, f in pairs(first) do E[#E + 1] = { t = f.t, kind = "land", z = z, x = f.x, y = f.y } end
    local ORD = { land = 0, run = 1 }
    table.sort(E, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        if a.kind ~= b.kind then return (ORD[a.kind] or 2) .. a.kind < (ORD[b.kind] or 2) .. b.kind end
        if a.lvl and b.lvl and a.lvl ~= b.lvl then return a.lvl < b.lvl end
        return tostring(a.n or a.z or a.dg) < tostring(b.n or b.z or b.dg)
    end)
    return E
end

-- a dungeon's best run: the whole of it first, then more bosses, fewer deaths, less time
-- (a farm's run only when there is no other: Farm.lua)
local function Better(a, b)
    local fa, fb = a.deed and a.deed.farm and 1 or 0, b.deed and b.deed.farm and 1 or 0
    if fa ~= fb then return fa < fb end
    if (a.clear and 1 or 0) ~= (b.clear and 1 or 0) then return a.clear end
    if a.bosses ~= b.bosses then return a.bosses > b.bosses end
    if (a.deaths or 0) ~= (b.deaths or 0) then return (a.deaths or 0) < (b.deaths or 0) end
    return a.len < b.len
end
local HOUR = 3600
local function DayNo(t) local d = date("*t", t) return floor(time({ year = d.year, month = d.month, day = d.day, hour = 12 }) / 86400 + 0.5) end
P.DayNo = DayNo

P.MOST = { grind = 2, crawl = 2, montage = 2, climb = 2, rounds = 1, beating = 1, nights = 2 }
function P.Direct(db, E, want)
    local runs, order = {}, {}
    for _, e in ipairs(E) do
        if e.kind == "run" then
            if not runs[e.dg] then runs[e.dg] = {} order[#order + 1] = e.dg end
            local l = runs[e.dg]
            l[#l + 1] = e
            e.nth = #l
        end
    end
    for _, l in pairs(runs) do for _, e in ipairs(l) do e.of = #l end end
    local best = {}
    for dg, l in pairs(runs) do for _, e in ipairs(l) do if not best[dg] or Better(e, best[dg]) then best[dg] = e end end end
    local K = {}
    local function Cand(o) K[#K + 1] = o return o end
    -- a level is worth what it cost: the early ones come by the hour. The round ones a little more, sixty the most
    local function Level(l)
        l = l or 30
        return 2.5 + l / 12 + (l == 60 and 30 or l == 40 and 6 or l % 10 == 0 and 2 or 0)
    end

    -- 1. a stretch in one land: whatever happened there, fights and quests and levels alike
    local ch
    local function Close()
        if ch and #ch >= 3 then
            local s, run, q, qg = 0, 0, 0, -1e9
            ch.K, ch.Q, ch.L, ch.F = 0, 0, 0, 0
            for _, e in ipairs(ch) do
                if e.kind == "kill" then run = run + (e.x2 or 1) ch.K = ch.K + (e.x2 or 1) s = s + 4 * (e.x2 or 1) + min(5, run - 1)
                elseif e.kind == "death" then ch.F = ch.F + 1 run = 0 s = s + 0.5
                elseif e.kind == "quest" then ch.Q = ch.Q + 1 s = s + (e.t - qg > 600 and 1.6 or 0.6) qg = e.t
                elseif e.kind == "level" then ch.L = ch.L + 1 ch.lvl = e.lvl s = s + Level(e.lvl)
                elseif e.kind == "land" then s = s + 2 end
            end
            local n = min(13, #ch)
            Cand({ form = ch.K >= 3 and "hunt" or "journey", s = s, len = 6 + 0.9 * n, list = ch, z = ch.z, t0 = ch[1].t, t1 = ch[#ch].t, K = ch.K, Q = ch.Q, L = ch.L, F = ch.F, lvl = ch.lvl })
        end
        ch = nil
    end
    for _, e in ipairs(E) do
        if e.kind == "run" then Close()
        elseif e.z and not e.city then
            if ch and (ch.z ~= e.z or e.t - ch[#ch].t > 2.5 * HOUR) then Close() end
            ch = ch or { z = e.z }
            ch[#ch + 1] = e
        end
    end
    Close()
    -- 2. a hunt over many lands in one sitting
    local g
    local function Shut()
        if g and #g >= 4 then
            local z, n = {}, 0
            for _, e in ipairs(g) do if not z[e.z] then z[e.z] = true n = n + 1 end end
            if n >= 3 then Cand({ form = "montage", s = 6 * #g + 3 * n, len = 5 + 1.3 * min(13, #g), list = g, zones = n, t0 = g[1].t, t1 = g[#g].t, K = #g }) end
        end
        g = nil
    end
    for _, e in ipairs(E) do
        if e.kind == "kill" then
            if g and e.t - g[#g].t > 3.2 * HOUR then Shut() end
            g = g or {}
            g[#g + 1] = e
        end
    end
    Shut()
    -- 3. a day of many dungeons; 4. the same one over and over
    local days, dl = {}, {}
    for _, e in ipairs(E) do
        if e.kind == "run" and e.bosses > 0 then local d = DayNo(e.t) if not days[d] then days[d] = {} dl[#dl + 1] = d end days[d][#days[d] + 1] = e end
    end
    for _, d in ipairs(dl) do
        local l, seen, n = days[d], {}, 0
        for _, e in ipairs(l) do if not seen[e.dg] or Better(e, seen[e.dg]) then n = n + (seen[e.dg] and 0 or 1) seen[e.dg] = e end end
        if n >= 3 then
            local show = {}
            for _, e in ipairs(l) do if seen[e.dg] == e then show[#show + 1] = e end end
            Cand({ form = "crawl", s = 9 * n + #l, len = 3 + 2.2 * n, list = show, all = l, n = n, t0 = l[1].t, t1 = l[#l].t + l[#l].len })
        end
    end
    for _, dg in ipairs(order) do
        local l, i = runs[dg], 1
        local top
        while i <= #l do
            local j = i
            while l[j + 1] and l[j + 1].t - l[j].t < 26 * HOUR and l[j + 1].t - l[i].t < 72 * HOUR and j - i < 11 do j = j + 1 end
            if j - i + 1 >= 4 and (not top or j - i > top[2] - top[1]) then top = { i, j } end
            i = j + 1
        end
        -- a raid comes back week after week: its nights together
        if P.RAID[dg] and #l >= 4 then
            local list, at = {}, #l -- the nights that led up to the best one, which gets its painting
            for k, e in ipairs(l) do if e == best[dg] then at = k > 4 and k - 1 or #l end end
            for k = max(1, at - 11), at do if l[k] ~= best[dg] then list[#list + 1] = l[k] end end
            Cand({ form = "nights", s = 4 * #list, len = 5.5 + 0.8 * #list, dg = dg, twice = true, list = list, t0 = list[1].t, t1 = list[#list].t + list[#list].len })
            top = nil
        end
        if top then
            local list = {}
            for k = top[1], top[2] do list[#list + 1] = l[k] end
            Cand({ form = "grind", s = 5 * #list, len = 5.5 + 0.8 * #list, dg = dg, list = list, t0 = list[1].t, t1 = list[#list].t + list[#list].len })
        end
    end
    -- 5. the best run of a dungeon whose bosses were written down, walked room by room
    for _, dg in ipairs(order) do
        local pick
        for _, e in ipairs(runs[dg]) do
            local n = 0
            if e.deed then for _, d in ipairs(db.deeds or {}) do if d.k == "boss" and d.dg == P.Raw(dg) and d.t >= e.deed.t - 5 and d.t <= (e.deed.stop or e.t + e.len) + 5 then n = n + 1 end end end
            e.named = n
            if n >= 4 and (not pick or Better(e, pick)) then pick = e end
        end
        -- only if it is the best, or as good as: a lesser run isn't shown as the best
        if pick and (pick == best[dg] or pick.bosses >= best[dg].bosses) then
            Cand({ form = "trip", s = 2.6 * pick.named + (P.RAID[dg] and 14 or 0) + 4, len = 9 + 0.8 * pick.named, dg = dg, e = pick, t0 = pick.t, t1 = pick.stop or pick.t + pick.len, of = #runs[dg] })
        end
    end

    -- 6. ten levels, land after land; 7. a day of quests in many lands
    local dec = {}
    for _, e in ipairs(E) do
        if e.kind == "level" and e.lvl and not e.city and e.z then
            local d = floor((e.lvl - 1) / 10)
            dec[d] = dec[d] or {}
            table.insert(dec[d], e)
        end
    end
    for d = 0, 5 do
        local l, z, n = dec[d] or {}, {}, 0
        for _, e in ipairs(l) do if not z[e.z] then z[e.z] = true n = n + 1 end end
        if #l >= 6 and n >= 3 then
            Cand({ form = "climb", s = 3.4 * #l + 3 * n + (l[#l].lvl == 60 and 20 or 0), len = 5 + 1.25 * #l, list = l, zones = n, t0 = l[1].t, t1 = l[#l].t, K = 0, from = l[1].lvl, to = l[#l].lvl })
        end
    end
    local qd, ql = {}, {}
    for _, e in ipairs(E) do
        if e.kind == "quest" and not e.city then
            local d = DayNo(e.t)
            if not qd[d] then qd[d] = {} ql[#ql + 1] = d end
            table.insert(qd[d], e)
        end
    end
    local top
    for _, d in ipairs(ql) do
        local z, n = {}, 0
        for _, e in ipairs(qd[d]) do if not z[e.z] then z[e.z] = true n = n + 1 end end
        if n >= 3 and #qd[d] >= 9 and (not top or #qd[d] > #qd[top.d]) then top = { d = d, n = n } end
    end
    if top then
        local l, was = {}, nil
        for _, e in ipairs(qd[top.d]) do -- one stop for each land you got to
            if was and was.z == e.z then was.took = was.took + 1 else e.took = 1 l[#l + 1] = e was = e end
        end
        if #l <= 9 then
            local all = qd[top.d]
            Cand({ form = "rounds", s = 1.3 * #all + 3 * top.n, len = 5 + 1.4 * #l, list = l, all = all, zones = top.n, t0 = all[1].t, t1 = all[#all].t, K = 0 })
        end
    end
    -- 8. a bad day: you died, and died, and died again
    local bad
    for i, e in ipairs(E) do
        if e.kind == "death" and e.z then
            local l, kills = {}, 0
            for j = i, #E do
                local o = E[j]
                if o.t - e.t > 75 * 60 then break end
                if o.kind == "death" and o.z == e.z then l[#l + 1] = o elseif o.kind == "kill" then kills = kills + (o.x2 or 1) end
            end
            if #l >= 4 and kills <= 1 and (not bad or #l > #bad) then bad = l end
        end
    end
    if bad then
        while #bad > 6 do table.remove(bad) end
        Cand({ form = "beating", s = 6 * #bad, len = 7 + 1.7 * #bad, list = bad, z = bad[1].z, t0 = bad[1].t, t1 = bad[#bad].t, K = 0, Q = 0, L = 0, F = #bad })
    end

    -- the life in eight parts, by the days you played: scenes are wanted from all of it
    local act, nact = {}, 0
    for _, e in ipairs(E) do local d = DayNo(e.t) if not act[d] then nact = nact + 1 act[d] = nact end end
    local function Part(c) return floor(((act[DayNo(c.t0)] or 1) - 1) / max(1, nact) * 8) end
    -- the pick: worth for its length, each repeat of a kind worth less, one scene a dungeon, no two over each other
    local used, busy, left, cut, part = {}, {}, want, {}, {}
    local function Free(c)
        for _, o in ipairs(cut) do
            if c.t0 < o.t1 and c.t1 > o.t0 then return false end
            if (c.form == "hunt" or c.form == "journey") and o.z == c.z then c.again = true end
        end
        if (used[c.form] or 0) >= (P.MOST[c.form] or 3) then return false end
        if c.dg and busy[c.dg] and not (c.twice and busy[c.dg] == "trip" or c.form == "trip" and busy[c.dg] == "nights") then return false end
        if c.form == "crawl" then for _, e in ipairs(c.list) do if busy[e.dg] then return false end end end
        return true
    end
    while true do
        local b, bv, br
        local bar = want - left < 40 and 0.2 or 0.4
        for i, c in ipairs(K) do
            if not c.on and c.len <= left + 3 then
                c.again = nil
                if Free(c) then
                    local v = min(5, c.s / (c.len + 4)) * 0.72 ^ (used[c.form] or 0) * (c.again and 0.3 or 1)
                    local rank = v * 0.75 ^ (part[Part(c)] or 0)
                    if v >= bar * (part[Part(c)] and 1 or 0.6) and (not br or rank > br) then b, bv, br = c, v, rank end
                end
            end
        end
        if not b then break end -- the life sets the length: whatever is worth showing goes in. A thin one is let off a little
        b.on, b.v = true, bv
        cut[#cut + 1] = b
        b.rank = #cut
        used[b.form] = (used[b.form] or 0) + 1
        part[Part(b)] = (part[Part(b)] or 0) + 1
        left = left - b.len
        if b.dg then busy[b.dg] = b.form end
        if b.form == "crawl" then for _, e in ipairs(b.list) do busy[e.dg] = true end end
    end
    table.sort(cut, function(a, b) return a.t0 < b.t0 end)
    -- every other dungeon opens its painting once, on its best run
    -- (five of them at most: the ones you ran the most)
    local ways = {}
    for dg, e in pairs(best) do if not busy[dg] and e.bosses >= 2 then ways[#ways + 1] = e end end
    table.sort(ways, function(a, b) if a.of ~= b.of then return a.of > b.of end return a.dg < b.dg end)
    for i = 1, min(5, #ways) do ways[i].open = true end
    return cut, K, runs
end
