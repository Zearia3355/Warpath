-- Warpath: FilmPlan
-- Your film's running order (docs/how-it-works.md, "Your film"): the scenes
-- FilmPick.lua chose, the road between them, and the camera, all laid out on
-- one clock before it starts. FilmDraw.lua and FilmEnd.lua draw it,
-- FilmSound.lua plays its cues, Film.lua is the window.
local ADDON, ns = ...
local W = { t = 0 }
ns.Film = W
local D, Plan, Pick, Inside = ns.ReplayDraw, ns.ReplayPlan, ns.FilmPick, ns.ReplayInside
local floor, sin, cos, exp, log, min, max, abs, pi, sqrt = math.floor, math.sin, math.cos, math.exp, math.log, math.min, math.max, math.abs, math.pi, math.sqrt
local Ease, Mix, Clamp = Plan.Ease, Plan.Mix, Plan.Clamp
local WW, SH, C01 = D.W, 624, D.C01 -- the picture above the bar at the foot
local WORLD = { 30000, 12350, 39400 } -- the whole world, a little further out, so the sky has the top to itself
local HOLD = 3.5 -- how long a stage lasts before the dive
W.BEAT = 0.55 -- and how far apart the rings beat out from the land it raised
local DayOf = Pick.DayNo
W.SH, W.HOLD, W.WORLD = SH, HOLD, WORLD
local S

---------------------------------------------------------------------------
-- Words and places
---------------------------------------------------------------------------
local function Comma(n)
    local s = tostring(floor(n + 0.5))
    while true do
        local k
        s, k = s:gsub("^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
local function Plural(n, s) return Comma(n) .. " " .. s .. (n == 1 and "" or s:match("s$") and "es" or "s") end
local function Day(t) return (date("%d %B", t):gsub("^0", "")) end
local function Zone(id) local i = C_Map.GetMapInfo(id) return i and i.name or "?" end
-- the short names a card has room for
local NAME = { [289] = "Scholomance", [329] = "Stratholme", [229] = "Blackrock Spire", [230] = "Blackrock Depths", [429] = "Dire Maul",
    [209] = "Zul'Farrak", [109] = "Sunken Temple", [70] = "Uldaman", [2981] = "Hyjal Summit", [3052] = "The Barrow Deeps",
    [3001] = "The Shaper's Terrace", [2994] = "Alcaz Prison", [2974] = "Blackmaw Hold", [2959] = "City of Dalaran",
    [2999] = "Ruins of Lordaeron", [2998] = "Excavation Site", [189] = "Scarlet Monastery" }
local function DgName(dg) return NAME[dg] or ns.DungeonLore.NameOf(dg) or "?" end
W.Comma, W.Plural, W.Day, W.Zone, W.DgName = Comma, Plural, Day, Zone, DgName

-- a moment's place on the big map, in yards
local function Place(e)
    local z, x, y = e.z, e.x, e.y
    local d = e.dg and Pick.DOOR[e.dg]
    if d then z, x, y = d[1], d[2], d[3] end
    if not z or not x then return end
    local r = Plan.Rect(z)
    if z == 2482 or not r or r.alone then return 20300 + (x - 0.5) * 2600, 7500 + (y - 0.5) * 1700 end
    return r.x + x * r.w, r.y + y * r.h
end

local function Part(t) -- the part of the day it began in
    local h = tonumber(date("%H", t))
    return h < 5 and "in the night" or h < 12 and "in the morning" or h < 17 and "in the afternoon" or "in the evening"
end
local function Span(s)
    local h = floor(s / 1800 + 0.5) / 2
    if s < 5400 / 2 then return "in " .. max(1, floor(s / 60 + 0.5)) .. " minutes" end
    if h == 1 then return "in an hour" elseif h == 1.5 then return "in an hour and a half" end
    return "in " .. floor(h) .. (h % 1 > 0 and " and a half" or "") .. " hours"
end
local NUM = { "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten", "Eleven", "Twelve" }
local function Num(n) return NUM[n] or tostring(n) end
W.Num = Num

-- the doors that stand too close on the big map lean apart, just enough to be told from each other
local OFF = {}
local function At(dg)
    local o = OFF[dg]
    if not o then
        local two = ns.DungeonLore.HALVES[dg] -- a roll there doesn't say which half: where the one you know is
        if two then for _, h in ipairs(two) do if OFF[h] then return OFF[h][1], OFF[h][2] end end end
        local x, y = Place({ dg = dg, x = 0 })
        o = { x or WORLD[1], y or WORLD[2] }
        OFF[dg] = o
    end
    return o[1], o[2]
end
W.At = At
local function Spread(E)
    OFF = {}
    local l = {}
    for _, e in ipairs(E) do
        if e.kind == "run" and not l[e.dg] and e.px then l[e.dg] = true l[#l + 1] = { dg = e.dg, x = e.px, y = e.py, x0 = e.px, y0 = e.py } end
    end
    table.sort(l, function(p, q) return p.dg < q.dg end)
    local least = 58 * WORLD[3] / WW
    for _ = 1, 60 do
        for i = 1, #l do for j = i + 1, #l do
            local p, q = l[i], l[j]
            local dx, dy = q.x - p.x, q.y - p.y
            local d = sqrt(dx * dx + dy * dy)
            if d < least then
                if d < 1 then dx, dy, d = 1, 0.4, 1.08 end
                local m = (least - d) / 2 * 0.5 / d
                p.x, p.y, q.x, q.y = p.x - dx * m, p.y - dy * m, q.x + dx * m, q.y + dy * m
            end
        end end
        for _, p in ipairs(l) do p.x, p.y = Mix(p.x, p.x0, 0.03), max(Mix(p.y, p.y0, 0.03), WORLD[2] - (SH / 2 - 128) * WORLD[3] / WW) end
    end
    for _, p in ipairs(l) do OFF[p.dg] = { p.x, p.y } end
    for _, e in ipairs(E) do if e.kind == "run" and OFF[e.dg] then e.px, e.py = OFF[e.dg][1], OFF[e.dg][2] end end
end

local function Order(S) -- the cues, in time; two at once stay as they were
    for i, c in ipairs(S.cue) do c.i = i end
    table.sort(S.cue, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a.i < b.i end)
end
-- The whole film for a save: who and class, for the title. The map between the
-- scenes gets a minute, however long the life: what doesn't fit goes by without
-- a stop. nil when there's nothing to show.
function W.Make(db, who, class, want)
    local thin, got = {}, nil
    for _ = 1, 8 do
        got = W.Lay(db, who, class, want, thin)
        if not got then return end
        local lap, n, ok = 0, 0, true
        for _, s in ipairs(got.shots) do if s.kind == "lapse" then lap = lap + s.len end end
        got.lap = lap
        for _, s in ipairs(got.shots) do
            if s.kind == "lapse" then
                n = n + 1
                local q = min(1, 13 / s.len) * (lap > 62 and s.len > 3 and 58 / lap or 1)
                if q < 0.97 then thin[n], ok = (thin[n] or 1) * max(0.3, q), false end
            end
        end
        if ok then break end
    end
    W.Pans(got)
    W.Pace(got)
    W.Pops(db, got)
    Order(got)
    return got
end
function W.Lay(db, who, class, want, thins)
    local thin, nlap = 1, 0
    local E = Pick.All(db)
    if #E < 2 then return end
    local cut = Pick.Direct(db, E, want or 165)
    S = { E = E, who = who, class = class, shots = {}, keys = {}, cue = {}, pins = {}, stops = {}, cut = cut }
    W.S = S
    for _, e in ipairs(E) do e.px, e.py = Place(e) end
    for _, e in ipairs(E) do if not e.px and e.dg then e.px, e.py = At(e.dg) end end -- a place with no door on the map
    Spread(E)
    S.t0, S.t1 = E[1].t, E[#E].t
    S.d0 = DayOf(S.t0)
    S.days = DayOf(S.t1) - S.d0 + 1
    local u = 0
    local function Key(t) -- life time never runs backwards
        local k = S.keys[#S.keys]
        if k and t < k[2] then t = k[2] end
        S.keys[#S.keys + 1] = { u, t }
    end
    local function Cue(at, name, v) S.cue[#S.cue + 1] = { at, name, v or 1 } end
    local function Shot(kind, o)
        o = o or {}
        o.kind, o.u0 = kind, u
        S.shots[#S.shots + 1] = o
        return o
    end
    local function End(s) s.len = u - s.u0 end

    -- who this is
    S.off = (function() local d = date("*t", S.t0) return d.hour * 3600 + d.min * 60 + d.sec end)() - S.t0 -- seconds into the first day
    local s = Shot("open")
    Key(S.t0)
    local lv = 0
    for _, e in ipairs(E) do if e.kind == "level" then lv = max(lv, e.lvl or 0) end end
    s.lv = lv > 0 and lv or UnitLevel and UnitLevel("player") or nil
    Cue(0.5, "gong", 1) Cue(1.3, "drum", 0.8)
    u = 3.6
    End(s)

    local seenDg = {}
    local function Took(e) -- a run is on the map from here on
        seenDg[e.dg] = (seenDg[e.dg] or 0) + 1
        e.u, e.count = u, seenDg[e.dg]
        S.pins[#S.pins + 1] = e
    end

    -- the days between: one pace all through, a little slower where things land
    local lapse = S.t1 - S.t0
    for _, c in ipairs(cut) do lapse = lapse - (c.t1 - c.t0) end
    local BASE = Clamp(26 / (lapse / 86400), 0.35, 1.15)
    local PACE = BASE
    local function Pass(a, b, least) -- from one moment to the next. Days with nothing in them rush by: slowly off, a blur, slowly in
        if b <= a then u = u + least return end
        local parts, at, full = {}, a, 0
        local function Part(q)
            local d = (q - at) / 86400
            if d <= 0 then return end
            local n = d > 1.6 and (0.75 + 0.5 * log(d)) * (0.4 + 0.6 * thin) or PACE * d
            parts[#parts + 1] = { at, q, n, d > 1.6 }
            full, at = full + n, q
        end
        for _, e in ipairs(E) do if e.t > a and e.t < b and e.kind ~= "death" and e.kind ~= "land" then Part(e.t) end end
        Part(b)
        local k = max(1, least / full)
        for _, p in ipairs(parts) do
            local n = p[4] and p[3] or p[3] * k
            if p[4] then
                Cue(u + n * 0.2, "whoosh", 0.7)
                for i = 1, 20 do
                    local g = i / 20
                    S.keys[#S.keys + 1] = { u + n * g, Mix(p[1], p[2], g * g * g * (g * (g * 6 - 15) + 10)) }
                end
            end
            u = u + n
            Key(p[2])
        end
    end
    local function Lapse(a, b, last)
        nlap = nlap + 1
        thin = thins[nlap] or 1
        PACE = BASE * thin
        local s = Shot("lapse", { ev = {}, thin = thin })
        Cue(u, "whoosh", 0.5)
        u = u + (S.shots[#S.shots - 1].kind == "open" and 0.2 or 0.8)
        Key(a)
        local ev, was = {}, nil
        for _, e in ipairs(E) do -- what's worth a stop on the way; the like of it, close by, makes one
            local late = e.t < a and (e.kind == "run" or e.kind == "level") and not e.u -- went by behind a scene
            if (e.t >= a or late) and e.t < b and not e.used then
                local w = e.kind == "run" and (e.nth == 1 and 6 or e.open and 9 or 2) or e.kind == "kill" and 4 or e.kind == "level" and ((e.lvl or 1) % 10 == 0 and 8 or thin == 1 and 7 or 3) or e.kind == "quest" and 1 or 0
                if w > 0 then
                    if was and was.kind == e.kind and e.kind ~= "run" and e.kind ~= "level" and was.z == e.z and e.t - was.t < 6 * 3600 then
                        was.more[#was.more + 1] = e
                        was.many = was.many + (e.x2 or 1)
                        was.w = was.w + w / 2
                    else
                        e.more, e.many, e.w = { e }, e.x2 or 1, w
                        ev[#ev + 1] = e
                        was = e
                    end
                end
            end
        end
        local room = max(1, floor(((b - a) / 86400 * PACE / 0.5 + 2) * thin))
        while #ev > room do -- too much for the time: the least of it goes by unsaid
            local k
            for i, e in ipairs(ev) do if (e.kind ~= "run" or thin < 1) and not e.mute and (not k or e.w < ev[k].w) then k = i end end
            if not k or ev[k].w > 7 then break end
            if ev[k].kind == "run" then ev[k].mute = true room = room + 1 else table.remove(ev, k) end
        end
        local t = a
        for _, e in ipairs(ev) do
                        Pass(t, e.t, (e.mute and 0.01 or e.kind == "run" and e.nth ~= 1 and 0.42 or 0.8) * min(1, 0.35 + thin))
            t = max(t, e.t)
            if e.mute then Took(e)
            elseif e.kind == "run" then
                Took(e)
                if e.open then
                    e.paint = 2.5
                    u = u + e.paint
                    Cue(u - 0.12, "ring", 3) -- back on its door
                    Key(e.t + e.len)
                    t = e.t + e.len
                else Cue(u, "bump", 0.7) end
            else
                e.u = u
                S.pins[#S.pins + 1] = e
                Cue(u, e.kind == "kill" and "hit" or e.kind == "level" and "ding" or "bump", 0.45)
            end
            s.ev[#s.ev + 1] = e
        end
        Pass(t, b, last and 1.4 or 0.55)
        End(s)
    end

    -- the stage: which land, held long enough to take it in, then down into it
    local function Stage(z, name, sub, t)
        local s = Shot("stage", { z = z, name = name, sub = sub })
        Key(t)
        Cue(u + 0.45, "whoosh", 0.7) Cue(u + 1.0, "land", 1)
        for i = 0, floor((HOLD - 1.1) / W.BEAT) do Cue(u + 1.0 + i * W.BEAT, "ring", i + 1) end -- each ring that beats outwards
        u = u + HOLD + 0.6
        Cue(u, "in", 1)
        End(s)
        Cue(u, "boom", 1)
        return s
    end
    -- The Spirit Healer: the first time you die in a scene, and after that only when the deaths pile up, for the
    -- last of three or more in one land inside three quarters of an hour. Three visits a film, each quicker. A
    -- bad day is all hers, and doesn't count.
    -- She stays until her line has been up long enough to read (Joe, 2026-12-28).
    local HEALS = ns.ReplayHud.HEALS
    local heals, visits = 0, 0
    local function Heal(e, len, first)
        heals = heals + 1
        e.line = HEALS[heals]
        e.go, e.fly = 0.4, 0.75 -- when your soul sets off, and how long it flies: she speaks when it gets there
        if heals > 1 then e.go, e.fly = 0.15, 0.4 end -- you know the way
        if e.line then len = max(len, e.go + e.fly + 1.4 + 0.05 * #e.line) end
        e.heal, e.nth, e.healT = true, heals, len
        local x, y, best = nil, nil, nil
        local foe = UnitFactionGroup("player") == "Alliance" and "H" or "A"
        local ref = { [0] = { 1434, -15422.9, -4160.4, -11168.8, 2220.8 }, [1] = { 1411, -1716.7, -7250.0, 1808.3, -1962.5 } }
        for c, l in pairs(ns.Spirits and ns.Spirits.LIST or {}) do -- the graveyards Warpath already knows, your side's and the shared ones
            local m = ref[c]
            local r = m and Plan.Rect(m[1])
            for _, g in ipairs(r and e.z ~= 2482 and l or {}) do
                if g[3] ~= foe then
                    local gx, gy = r.x + (m[5] - g[2]) / (m[5] - m[3]) * r.w, r.y + (m[4] - g[1]) / (m[4] - m[2]) * r.h
                    local d = (gx - e.px) ^ 2 + (gy - e.py) ^ 2
                    if not best or d < best then best, x, y = d, gx, gy end
                end
            end
        end
        if not best or best > 4000 ^ 2 then x, y = e.px + 500, e.py - 120 end
        local dx, dy = x - e.px, y - e.py
        local d = sqrt(dx * dx + dy * dy)
        local q = d < 420 and 420 / max(1, d) or 1 -- never so close that she stands on you
        e.gx, e.gy = e.px + (d < 1 and 420 or dx * q), e.py + dy * q
        e.far = max(d, 420)
    end
    local function Piled(c, e) -- how many deaths it ends, in this land, in three quarters of an hour
        local n = 0
        for _, o in ipairs(E) do if o.kind == "death" and o.z == e.z and o.t <= e.t and e.t - o.t < 2700 then n = n + 1 end end
        for _, o in ipairs(c.list) do if o.kind == "death" and o.t > e.t and o.t - e.t < 2700 then return 0 end end
        return n
    end
    -- a stretch in one land, down to its drops
    local function Zone5(c)
        local list, q = {}, nil
        local run = 0
        for _, e in ipairs(c.list) do
            e.used = true
            if e.kind == "death" and e.pvp then e.broke, run = run, 0 end
            if e.kind == "kill" then run = run + (e.x2 or 1) e.run = run end
            if e.kind == "quest" then
                if q and e.t - q.t < 900 then q.names[#q.names + 1] = e.n
                else q = e e.names = { e.n } list[#list + 1] = e end
            elseif e.kind == "kill" or e.kind == "level" then list[#list + 1] = e if e.kind == "level" then q = nil end
            elseif e.kind == "death" and (e.pvp or c.K < 3) then list[#list + 1] = e end
        end
        for _, e in ipairs(list) do
            if c.form == "beating" then visits = max(visits, 1) Heal(e, ({ 3.4, 2.2, 1.7 })[heals + 1] or 1.35)
            elseif e.kind == "death" and visits < 3 and not c.healed and (heals == 0 or Piled(c, e) >= 3) then visits = visits + 1 c.healed = true Heal(e, ({ 3.4, 2.5, 2.0 })[min(3, heals + 1)]) e.keep = true end
        end
        while #list > (c.K < 3 and 10 or 14) do -- the least of them steps aside, but is still counted
            local k, kv
            for i, e in ipairs(list) do
                local v = e.keep and 11 or e.kind == "kill" and 9 or e.kind == "level" and 12 or e.kind == "quest" and #e.names or (e.broke or 0) >= 3 and 8 or 0.5 + i * 0.01
                if not k or v < kv then k, kv = i, v end
            end
            table.remove(list, k)
        end
        Stage(c.z, Zone(c.z):upper(), Day(c.t0) .. ", " .. Part(c.t0), c.t0)
        local s = Shot("zone", { list = list, z = c.z, name = Zone(c.z):upper(), c = c, log = c.Q > c.K and c.Q >= 3 })
        if s.log then u = u + 0.45 end
        for i, e in ipairs(list) do
            local p = list[i - 1]
            local gap = 0.75
            if p then
                gap = p.kind == "level" and 1.7 or p.kind == "quest" and (s.log and 1.05 + 0.13 * min(5, #p.names) or 0.95) or p.heal and p.healT + 0.25 or p.kind == "death" and 1.15 or max(0.5, 1.05 - 0.13 * p.run)
                if e.kind == "death" then gap = max(gap, 0.8) end
            end
            u = u + gap
            if e.kind == "kill" then
                run = e.run
                e.words = run == 1 and "SLAIN" or run .. " IN A ROW"
                Cue(u, "hit", min(1, 0.55 + 0.08 * run))
            elseif e.kind == "death" then
                e.run = 0
                Cue(u, "fall", 0.6)
                if e.heal then Cue(u + e.go - 0.05, "soul", 0.8) Cue(u + e.healT - 0.45, "rise", 0.7) end
            elseif e.kind == "quest" then
                e.run = min(5, #e.names)
                e.words = #e.names == 1 and "QUEST DONE" or #e.names .. " QUESTS DONE"
                e.say = e.names[1]
                for _, n in ipairs(e.names) do if #n > #e.say then e.say = n end end
                Cue(u, "chime", 0.7)
            else
                e.run, e.words = 4, e.lvl and "LEVEL " .. e.lvl or "LEVEL UP"
                Cue(u, "ding", 1)
            end
            e.u, e.shot = u, s
            S.stops[#S.stops + 1] = e
            Key(e.t)
        end
        s.last = list[#list]
        u = u + (s.last.heal and s.last.healT + 0.3 or 1.45)
        s.wide = u
        Cue(u + 0.3, "gong", 0.7)
        local lines = {}
        local function Add(n, one, many) if n > 0 then lines[#lines + 1] = n == 1 and "1 " .. one or n .. " " .. many end end
        if c.form == "beating" then s.big = Num(#c.list):upper() .. " DEATHS IN " .. max(1, floor((c.t1 - c.t0) / 60 + 0.5)) .. " MINUTES"
        elseif c.K >= 3 or c.Q < 3 and c.K > 0 then s.big = c.K .. " SLAIN" Add(c.Q, "quest", "quests")
        elseif c.Q > 0 then s.big = c.Q .. (c.Q == 1 and " QUEST" or " QUESTS") Add(c.K, "kill", "kills")
        else s.big = Num(c.F):upper() .. " DEATHS" end
        if c.lvl then lines[#lines + 1] = "level " .. c.lvl end
        if c.F > 0 and c.K >= 3 then Add(c.F, "death", "deaths") end
        lines[#lines + 1] = c.form == "beating" and "and up again every time" or Span(c.t1 - c.t0)
        s.small = table.concat(lines, ", "):gsub("^%l", string.upper)
        u = u + 2.3
        End(s)
        Key(c.t1)
    end
    -- many lands in one sitting, never going back up
    local function Montage(c)
        local l = c.list
        if c.form == "montage" and #l > 13 then -- too many blows for one scene: the best stretch of them
            local k, kv = 1, -1
            for i = 1, #l - 12 do
                local v, z = 0, {}
                for j = i, i + 12 do v = v + (l[j].x2 or 1) if not z[l[j].z] then z[l[j].z] = true v = v + 2 end end
                if v > kv then k, kv = i, v end
            end
            local m, z = {}, {}
            c.zones = 0
            for j = k, k + 12 do m[#m + 1] = l[j] if not z[l[j].z] then z[l[j].z] = true c.zones = c.zones + 1 end end
            l, c.list = m, m
        end
        local days = DayOf(c.t1) - DayOf(c.t0) + 1
        if c.form == "climb" then Stage(l[1].z, "LEVELS " .. c.from .. " TO " .. c.to, Num(c.zones) .. " lands, " .. Plural(days, "day"), c.t0)
        elseif c.form == "rounds" then Stage(l[1].z, #c.all .. " QUESTS, ONE DAY", Day(c.t0) .. ", " .. c.zones .. " lands", c.t0)
        else Stage(l[1].z, Num(c.zones):upper() .. " LANDS", Day(c.t0) .. ", " .. Part(c.t0) .. ", " .. #l .. " kills", c.t0) end
        local st, has = S.shots[#S.shots], {}
        st.many = {}
        for _, e in ipairs(l) do if not has[e.z] then has[e.z] = true st.many[#st.many + 1] = e.z end end
        local s = Shot("montage", { list = l, c = c, z = l[1].z })
        local MODE = { "whip", "through", "whip", "road" }
        local hop = 0
        for i, e in ipairs(l) do
            local p = l[i - 1]
            local twice = p and e.t - p.t < 30
            local far = p and p.z ~= e.z
            if far then
                hop = hop + 1
                e.mode, e.fresh = MODE[(hop - 1) % 4 + 1], true
                e.lead = e.mode == "through" and 0.95 or 0.76
                Cue(u + 1 + e.lead * 0.41, e.mode == "through" and "in" or "pan", 1) -- halfway: the flash, or the camera at its fastest
            end
            u = u + (not p and 0.8 or far and e.lead + 1 or twice and 0.6 or p.over and 1.5 or 1)
            local again
            for j = 1, i - 1 do if l[j].n and l[j].n == e.n then again = true end end
            e.used, e.u, e.shot, e.run, e.words = true, u, s, i, i == 1 and "SLAIN" or i .. " IN A ROW"
            if c.form == "montage" then -- a double kill is told once, on its second blow
                if twice then e.over = "DOUBLE KILL" if not p.over then p.words = "" end end
                e.again = again
            end
            if c.form == "climb" then e.run, e.words, e.say = min(6, i), "LEVEL " .. e.lvl, nil
            elseif c.form == "rounds" then e.run, e.words, e.say = min(5, e.took), e.took == 1 and "QUEST DONE" or e.took .. " QUESTS DONE", e.n end
            S.stops[#S.stops + 1] = e
            Key(e.t)
            Cue(u, c.form == "climb" and "ding" or c.form == "rounds" and "chime" or "hit", min(1, 0.6 + 0.08 * i))
        end
        s.last = l[#l]
        u = u + 2.1
        End(s)
        Key(c.t1)
    end
    -- a day of dungeons: painting after painting
    local function Crawl(c)
        local s = Shot("crawl", { c = c, list = c.list })
        Key(c.t0)
        Cue(u + 0.2, "drum", 0.8) Cue(u + 0.8, "drum", 0.9)
        for _, e in ipairs(c.all) do e.used = true end
        for _, e in ipairs(c.list) do seenDg[e.dg] = 0 end
        u = u + 1.9
        s.bosses, s.mobs = 0, 0
        for _, e in ipairs(c.all) do s.bosses, s.mobs = s.bosses + e.bosses, s.mobs + e.mobs end
        for i, e in ipairs(c.list) do
            Key(e.t)
            e.paint = 2.8
            Took(e)
            for _, o in ipairs(c.all) do if o.dg == e.dg and o ~= e then seenDg[e.dg] = seenDg[e.dg] + 1 e.count = seenDg[e.dg] end end
            Cue(u, "whoosh", 0.8) Cue(u + 0.3, "gong", 0.7) Cue(u + 0.75, "bump", 0.7)
            u = u + e.paint - 0.25
        end
        Key(c.t1)
        s.done = u + 0.15
        Cue(s.done, "gong", 0.9)
        u = u + 2.9
        End(s)
        Key(c.t1)
    end
    local function Grind(c)
        local s = Shot("grind", { dg = c.dg, list = c.list, c = c, nights = c.form == "nights" })
        Key(c.t0)
        Cue(u + 0.2, "whoosh", 0.7)
        s.mobs, s.boss, s.time = 0, 0, 0
        for i, e in ipairs(c.list) do
            e.used = true
            u = u + (i == 1 and 1.5 or i == 2 and 1.2 or max(0.5, 1.05 - 0.09 * i))
            e.sofar = s.mobs
            s.mobs, s.boss, s.time = s.mobs + e.mobs, s.boss + e.bosses, s.time + e.len
            Took(e)
            Key(e.t)
            Cue(u, "bump", min(1, 0.6 + 0.05 * i)) Cue(u, "drum", min(1, 0.5 + 0.06 * i))
        end
        local d = DayOf(c.t1) - DayOf(c.t0) + 1
        if c.form == "nights" then s.title = #c.list .. " NIGHTS IN " .. (d < 14 and d .. " DAYS" or floor(d / 7 + 0.5) .. " WEEKS") s.nights = true else
        s.title = #c.list .. (d == 1 and (tonumber(date("%H", c.t0)) >= 17 and " RUNS IN ONE NIGHT" or " RUNS IN ONE DAY") or " RUNS IN " .. d .. " DAYS")
        end
        s.done = u + 0.75
        Cue(s.done, "gong", 0.9)
        u = u + 3.2
        End(s)
        Key(c.t1)
    end
    local function Trip(c)
        local dg = c.dg
        local s = Shot("arrive", { dg = dg, name = DgName(dg):upper(), sub = c.of > 1 and "Best run, " .. Day(c.t0) or Day(c.t0) .. ", " .. Plural(c.e.bosses, "boss") })
        Key(c.t0)
        Cue(u + 0.03, "ring", 2) Cue(u + 0.33, "ring", 4) Cue(u + 0.35, "land", 1)
        u = u + 2.1
        End(s)
        local d = c.e.deed
        local e = { kind = "run", t = d.t, stop = d.stop, z = d.z, n = d.name, dg = Pick.Raw(dg), count = d.bosses, last = d.last,
            deaths = d.deaths or 0, bosses = {}, pace = "brief", lvls = {}, nth = 0 }
        e.who, e.log = Inside.Log(e.dg, d.t)
        for _, b in ipairs(db.deeds) do
            if b.k == "boss" and b.dg == e.dg and b.t >= e.t and b.t <= e.stop + 5 then e.bosses[#e.bosses + 1] = { t = b.t, n = b.name } end
        end
        e.trip = Inside.Plan(e)
        local rate = Clamp(e.trip.L / (6 + 1.0 * #e.bosses), 1.0, 1.5)
        s = Shot("trip", { e = e, dg = dg, rate = rate })
        Cue(u, "whoosh", 0.8)
        for _, g in ipairs(e.trip.seg) do if g.t == "kill" then Cue(u + g.a / rate, "bump", 0.7) end end
        u = u + e.trip.L / rate
        End(s)
        Key(e.stop)
        c.e.used = true
        local at = u
        u = u - 0.3
        Took(c.e)
        u = at
    end
    local function Leave(c) -- what a scene leaves behind on the big map
        local z = {}
        for _, e in ipairs(c.list) do
            if e.kind == "kill" or (c.form == "journey" or c.form == "rounds") and e.kind == "quest" and c.K < 3 then
                local k = e.kind .. e.z
                if not z[k] then z[k] = { kind = e.kind, z = e.z, u = u + 0.75, t = e.t, px = 0, py = 0, n = 0, many = 0, quiet = true } S.pins[#S.pins + 1] = z[k] end
                z[k].px, z[k].py, z[k].n, z[k].many = z[k].px + e.px, z[k].py + e.py, z[k].n + 1, z[k].many + (e.x2 or 1)
            end
        end
        for _, p in pairs(z) do p.px, p.py = p.px / p.n, p.py / p.n end
    end
    local DO = { hunt = Zone5, journey = Zone5, beating = Zone5, montage = Montage, climb = Montage, rounds = Montage, crawl = Crawl, grind = Grind, nights = Grind, trip = Trip,
        fair = function(c) local s = Shot("fair") Key(c.t0) u = u + W.FairShot(s, c, u, Cue) End(s) end }
    for _, c in ipairs(cut) do for _, e in ipairs(c.all or c.list or { c.e }) do e.used = true end end
    for _, c in ipairs(W.Fairs(db, E, cut)) do cut[#cut + 1] = c end -- the side shows, each at the end of its day (FilmFair.lua)
    for i, c in ipairs(cut) do c.i = i end
    table.sort(cut, function(p, q) if p.t0 ~= q.t0 then return p.t0 < q.t0 end return p.i < q.i end)
    local at = S.t0
    for i, c in ipairs(cut) do
        Lapse(at, c.t0)
        DO[c.form](c)
        if c.z or c.form == "montage" or c.form == "rounds" then Leave(c) end
        at = c.t1
    end
    Lapse(at, S.t1 + 1, true)
    W.Ending(db, S, function(du) u = u + du return u end, Shot, End, Cue)
    S.len = u
    S.scenes = {} -- where the scenes that get a proper look lie in the life, for the bar at the foot
    for _, q in ipairs(S.shots) do
        if q.kind == "zone" or q.kind == "montage" or q.kind == "trip" or q.kind == "grind" or q.kind == "crawl" or q.play then
            S.scenes[#S.scenes + 1] = { W.TimeAt(q.u0 + 0.02), W.TimeAt(q.u0 + q.len - 0.02), q }
        end
    end
    table.sort(S.cue, function(p, q) return p[1] < q[1] end)
    table.sort(S.pins, function(p, q) if p.u ~= q.u then return p.u < q.u end return p.t < q.t end)
    return S
end

local function ShotAt(u)
    local s, i = S.shots[1], 1
    for j, q in ipairs(S.shots) do if u >= q.u0 then s, i = q, j end end
    return s, S.shots[i - 1]
end
W.ShotAt = ShotAt
-- the time in the life at film second u; and the film second a time comes by
local function TimeAt(u)
    local K = S.keys
    local n = #K
    if u <= K[1][1] then return K[1][2] end
    if u >= K[n][1] then return K[n][2] end
    local a, b = 1, n
    while b - a > 1 do
        local m = floor((a + b) / 2)
        if K[m][1] <= u then a = m else b = m end
    end
    local p, q = K[a], K[b]
    return q[1] > p[1] and Mix(p[2], q[2], (u - p[1]) / (q[1] - p[1])) or q[2]
end
W.TimeAt = TimeAt
function W.When(t)
    for i, k in ipairs(S.keys) do
        if k[2] >= t then
            local p = S.keys[i - 1]
            return p and k[2] > p[2] and Mix(p[1], k[1], (t - p[2]) / (k[2] - p[2])) or k[1]
        end
    end
    return S.len
end
-- which day of the life a time is in (1 on), and how far into that day, in hours
function W.DayAt(t)
    local s = t + S.off
    local d = floor(s / 86400)
    return d + 1, (s - d * 86400) / 3600
end
local function StopAt(s, u) -- the blow the camera is on in this shot, and the one before it
    local now, prev
    for _, e in ipairs(s.list) do if u >= e.u - (e.lead or 0.24) then prev, now = now, e end end
    return now, prev
end
W.StopAt = StopAt
-- the land the camera is in, for the map under it; none from high up
function W.ZoneNow()
    local s = ShotAt(W.t)
    if s.kind == "stage" or s.kind == "zone" then return s.z end
    if s.kind == "montage" then
        local e, p = StopAt(s, W.t)
        if e and e.mode == "through" and W.t < e.u - e.lead * 0.59 then e = p end
        return e and e.z or s.z
    end
    return nil
end

---------------------------------------------------------------------------
-- The camera
---------------------------------------------------------------------------
local function Fit(s) -- all of a shot's drops, or the first land's in a montage
    if s.fit then return unpack(s.fit) end
    local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
    for _, e in ipairs(s.list) do if e.px and e.z == s.z then x0, x1, y0, y1 = min(x0, e.px), max(x1, e.px), min(y0, e.py), max(y1, e.py) end end
    local r = Plan.Rect(s.z)
    local w = Clamp(max((x1 - x0) * 1.55, (y1 - y0) * 1.75 * WW / SH), min(3000, r.w), max(3000, r.w * 1.05))
    if s.log then w = Clamp(w * 1.5, 4200, r.w * 1.35) end
    s.fit = { (x0 + x1) / 2 + (s.log and w * 0.17 or 0), (y0 + y1) / 2 + w * 0.05, w }
    return unpack(s.fit)
end
local function Lerp(ax, ay, aw, bx, by, bw, g) -- a zoom slides so that what it's after grows out of its own spot
    local w = exp(Mix(log(aw), log(bw), g))
    local q = abs(log(aw / bw)) > 0.8 and (aw - w) / (aw - bw) or g
    return Mix(ax, bx, q), Mix(ay, by, q), w
end
local function OnStop(s, e, u) -- held on a blow, creeping in
    local a = u - e.u
    if e.heal then -- off with your soul to the graveyard, and there while she has her word
        local near = min(2500, s.fit and s.fit[3] * 0.72 or 2500)
        local g = Ease((a - e.go) / (e.fly * 0.8))
        local wide = max(near, min(e.far * 1.5, 5200))
        local ox = s.log and wide * 0.17 or 0
        return Mix(e.px, e.gx, 0.72 * g) + ox, Mix(e.py, e.gy, 0.72 * g) - near * 0.052, Mix(near * 1.12, wide, g) * (1 - 0.03 * C01(a / e.healT))
    end
    if s.log then
        local fx, fy, fw = Fit(s)
        fx = fx - fw * 0.17
        local w = fw * (0.80 - 0.02 * C01(a + 0.3))
        return Mix(fx, e.px, 0.75) + w * 0.17, Mix(fy, e.py, 0.8) - w * 0.03, w
    end
    local near = min(2500, s.fit and s.fit[3] * 0.72 or 2500)
    return e.px, e.py - near * 0.052, near * (e.kind == "death" and 1.12 or 1) * (1 - (e == s.last and 0.10 or 0.05) * C01((a + 0.3) / 1.6)) * (a >= 0 and 1 - 0.07 * exp(-a * 7) or 1)
end
local function Fighting(s, u)
    local fx, fy, fw = Fit(s)
    fw = fw * (0.9 + 0.1 * Ease((u - s.u0) / 0.35))
    local e, p = StopAt(s, u)
    local x, y, w
    if not e then x, y, w = fx, fy, fw
    elseif s.wide and u >= s.wide - 0.05 then
        local px, py, pw = OnStop(s, e, u)
        x, y, w = Lerp(px, py, pw, fx, fy, fw * (1 - 0.02 * (u - s.wide)), Ease((u - s.wide + 0.05) / 0.4))
    else
        local lead = e.lead or 0.24
        local g = C01((u - e.u + lead) / (lead * 0.82))
        local bx, by, bw = OnStop(s, e, u)
        if g >= 1 then x, y, w = bx, by, bw
        elseif not p then x, y, w = Lerp(fx, fy, fw, bx, by, bw, Ease(g))
        else
            local px, py, pw = OnStop(s, p, u)
            if e.mode == "through" then -- into one blow, out of the next
                if g < 0.5 then x, y, w = px, py, pw * exp(-2.2 * (g * 2) ^ 2)
                else x, y, w = bx, by, bw * exp(1.6 * (1 - (g - 0.5) * 2) ^ 3) end
            else
                local far = sqrt((bx - px) ^ 2 + (by - py) ^ 2)
                local q = g < 0.5 and 4 * g ^ 3 or 1 - (2 - 2 * g) ^ 3 / 2
                x, y, w = Lerp(px, py, pw, bx, by, bw, q)
                w = w + (e.mode and min(far * 0.35, 5200) or far * 0.12) * sin(pi * q)
            end
        end
    end
    for _, h in ipairs(s.list) do
        local b = u - h.u
        if b >= 0 and b < 0.4 and h.kind ~= "quest" then
            local m = w * (h.kind == "death" and 0.013 or 0.006 + 0.0012 * h.run) * exp(-b * 11)
            x, y = x + sin(b * 95) * m, y + cos(b * 80) * m
        end
    end
    return x, y, w
end
-- The long, fast pans between two blows in one land: marked, to be seen (FilmPace.lua) and heard.
function W.Pans(S)
    for _, s in ipairs(S.shots) do
        if s.kind == "zone" and not s.log then
            local _, _, fw = Fit(s)
            local near, p, last = min(2500, fw * 0.72), nil, -9
            for _, e in ipairs(s.list) do
                if p and not p.heal and not e.mode and sqrt((e.px - p.px) ^ 2 + (e.py - p.py) ^ 2) > near * 0.25 and e.u - last > 2.5 then
                    e.pan, last = true, e.u
                    S.cue[#S.cue + 1] = { e.u - 0.14, "pan", 0.7 }
                end
                p = e
            end
        end
    end
    Order(S)
end
-- middle and width, in yards, at film second u
function W.Cam(u)
    local s, p = ShotAt(u)
    local a = u - s.u0
    if s.kind == "zone" or s.kind == "montage" then return Fighting(s, u) end
    if s.kind == "stage" then
        local r = Plan.Rect(s.z)
        local lean = Ease((a - 0.5) / 2.4) * 0.12 -- a lean towards it, then the dive
        local x, y, w = Mix(WORLD[1], r.x + r.w / 2, lean), Mix(WORLD[2], r.y + r.h / 2, lean), WORLD[3] * (1 - lean * 0.9)
        local g = C01((a - HOLD) / (s.len - HOLD))
        if g <= 0 then return x, y, w end
        for i, q in ipairs(S.shots) do
            if q == s then
                local fx, fy, fw = Fit(S.shots[i + 1])
                return Lerp(x, y, w, fx, fy, fw * 0.9, g * g * (3 - 2 * g))
            end
        end
    end
    if p and (p.kind == "zone" or p.kind == "montage") and a < 0.75 then
        local x, y, w = Fighting(p, u)
        return Lerp(x, y, w, WORLD[1], WORLD[2], WORLD[3], Ease(a / 0.75))
    end
    return WORLD[1], WORLD[2], WORLD[3]
end
