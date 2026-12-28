-- Warpath: FilmEnd
-- How your film ends (docs/how-it-works.md, "Your film"): the whole life once
-- more on one map, up to three things worth a scene of their own, and the page
-- of numbers. W.Facts weighs everything the save can say; the page takes the
-- most remarkable.
local ADDON, ns = ...
local W = ns.Film
local D, H, Plan, Pick = ns.ReplayDraw, ns.ReplayHud, ns.ReplayPlan, ns.FilmPick
local floor, sin, cos, exp, log, min, max, abs, pi, sqrt, atan2 = math.floor, math.sin, math.cos, math.exp, math.log, math.min, math.max, math.abs, math.pi, math.sqrt, math.atan2
local WW, SH, Rnd, C01, ART = D.W, W.SH, D.Rnd, D.C01, D.ART
local Ease, Mix, Clamp = Plan.Ease, Plan.Mix, Plan.Clamp
local Say, Slam = H.Say, H.Slam
local DayOf, Draw, SKYH = Pick.DayNo, W.Draw, W.SKYH
local Comma, Plural, Day, Zone, DgName = W.Comma, W.Plural, W.Day, W.Zone, W.DgName
local kit = W.kit
local X, Y, Tex, Rect, Glow, Disc, Width = kit.X, kit.Y, kit.Tex, kit.Rect, kit.Glow, kit.Disc, kit.Width
local ClassRGB, HexOf, ClassIcon, LandAt, World, Icon = kit.ClassRGB, kit.HexOf, kit.ClassIcon, kit.LandAt, kit.World, kit.Icon
local Vign, Fits, Card, Crit, Sky, Streaks = kit.Vign, kit.Fits, kit.Card, kit.Crit, kit.Sky, kit.Streaks
local SHAPE, SKULL, HEAT, FILM, LAND, OUT, GOLD, INK, DIM = kit.SHAPE, kit.SKULL, kit.HEAT, kit.FILM, kit.LAND, kit.OUT, kit.GOLD, kit.INK, kit.DIM

local lands
local function Lands() -- every land on the two continents
    if not lands then
        lands = {}
        for z in pairs(SHAPE) do
            local r = Plan.Rect(z)
            if r and not r.alone and z ~= 2482 and z ~= 2652 then lands[#lands + 1] = z end
        end
        table.sort(lands)
    end
    return lands
end
local function Kalimdor() -- top to bottom, in yards, and the line down its middle
    local y0, y1, x0, x1 = 1e9, -1e9, 1e9, -1e9
    for _, z in ipairs(Lands()) do
        local r, q = Plan.Rect(z), SHAPE[z]
        if r.on == 1414 then
            y0, y1 = min(y0, r.y + q[3] * r.h), max(y1, r.y + q[4] * r.h)
            x0, x1 = min(x0, r.x + q[1] * r.w), max(x1, r.x + q[2] * r.w)
        end
    end
    return y0, y1, (x0 + x1) / 2
end
local function Hours(n) -- "1 hour and 6 minutes"
    local m = floor(n / 60 + 0.5)
    local h = floor(m / 60)
    m = m % 60
    return (h > 0 and Plural(h, "hour") or "") .. (h > 0 and h < 5 and m > 0 and " and " or "") .. ((h < 5 and m > 0) and Plural(m, "minute") or "")
end
local function Clock(h) return (h % 12 == 0 and 12 or h % 12) .. (h < 12 and " AM" or " PM") end
local function One(n) return n < 10 and (("%.1f"):format(n):gsub("%.0$", "")) or Comma(n) end

-- Everything the save can say about a life, each with how far out of the ordinary it is. The page takes the most remarkable.
function W.Facts(db)
    local S = W.S
    local F = {}
    local function Add(id, s, big, line, art, x) F[#F + 1] = { id = id, s = s, big = big, line = line, art = art, x = x } end
    local E, Life = S.E, ns.Life
    local T = Life and Life.Totals and Life.Totals() or {}
    local n = { kill = 0, death = 0, quest = 0, run = 0, land = 0, level = 0 }
    local hour, day, mobs, bosses, inside, wins, wsum, land, class, dg = {}, {}, 0, 0, 0, 0, 0, {}, {}, {}
    for h = 0, 23 do hour[h] = 0 end
    for _, e in ipairs(E) do
        n[e.kind] = (n[e.kind] or 0) + (e.kind == "kill" and e.x2 or 1)
        local d = DayOf(e.t)
        day[d] = day[d] or { kill = 0, death = 0, quest = 0, run = 0 }
        if day[d][e.kind] then day[d][e.kind] = day[d][e.kind] + 1 end
        if e.kind ~= "land" then local h = tonumber(date("%H", e.t)) hour[h] = hour[h] + 1 end
        if e.kind == "run" then
            mobs, bosses, inside = mobs + e.mobs, bosses + e.bosses, inside + e.len
            dg[e.dg] = (dg[e.dg] or 0) + 1
        elseif e.kind == "roll" and e.roll then wins, wsum = wins + 1, wsum + e.roll
        elseif e.kind == "death" then
            land[e.z] = (land[e.z] or 0) + 1
        end
        if (e.kind == "kill" or e.kind == "death" and e.pvp) and e.c then
            class[e.c] = class[e.c] or { 0, 0 }
            local i = e.kind == "kill" and 1 or 2
            class[e.c][i] = class[e.c][i] + 1
        end
    end
    local function Top(t, f)
        local k, v
        for a, b in pairs(t) do local c = f and f(b) or b if not v or c > v or c == v and tostring(a) < tostring(k) then k, v = a, c end end
        return k, v
    end
    F.n, F.day, F.hour, F.bosses, F.mobs = n, day, hour, bosses, mobs
    -- the three that get a scene of their own
    local y0, y1 = Kalimdor()
    local yards = db.yards or 0
    if yards > (y1 - y0) * 2 then
        F.miles = { big = Comma(yards / 1760) .. " MILES", line = "The length of Kalimdor, " .. Comma(yards / (y1 - y0)) .. " times", times = floor(yards / (y1 - y0) + 0.5) }
    end
    local all = mobs + (T.mobs or 0)
    if all >= 200 then
        F.monsters = { n = all, big = Comma(all) .. " MONSTERS", line = inside > 0 and mobs > 100 and "One every " .. Comma(inside / mobs) .. " seconds inside a dungeon" or "And those are only the ones it wrote down" }
    end
    local ph, pv = 0, -1
    for h = 0, 23 do if hour[h] > pv then ph, pv = h, hour[h] end end
    F.clock = { hour = hour, peak = ph, max = max(1, pv), big = Clock(ph), line = "More happens to you in this hour than any other" }
    -- the rest
    local ghost = (db.ghostYards or 0) / 1760
    if ghost >= 1 then Add("ghost", 1 + ghost / 12, One(ghost) .. " miles", "walked as a ghost" .. (yards > 0 and ", 1 mile in every " .. Comma(yards / 1760 / ghost) or ""), "ghost") end
    if n.run >= 3 then Add("bosses", 0.9 + bosses / 60, Plural(bosses, "boss"), "dead at your feet, in " .. Plural(n.run, "run"), "dg", Top(dg)) end
    local met, back = Life and db.life and (db.life.odd and db.life.odd.metN or Life.Count(db.life.met)) or 0, 0
    if Life and Life.Runs then
        local with = {}
        for i = 1, Life.Runs() do
            local r = Life.Run(i)
            for _, p in ipairs(r and type(r.party) == "table" and r.party or {}) do with[p] = (with[p] or 0) + 1 end
        end
        for _, c in pairs(with) do if c >= 2 then back = back + 1 end end
    end
    if back >= 3 then Add("back", 1 + back / 12, Plural(back, "player"), "came back for another dungeon with you", "friends") end
    if met >= 10 then Add("met", 0.8 + met / 90, Plural(met, "player"), "crossed your path, friend or foe", "met") end
    if wins >= 5 then local m = wsum / wins Add("roll", 1 + abs(m - 67) / 12, ("%.0f"):format(m), "is your average winning roll out of 100", "dice") end
    if n.death >= 5 then Add("healer", 0.9 + n.death / 45, n.death .. " times", "the Spirit Healer has put you back on your feet", "healer") end
    local big, bigN = Top(dg)
    if big and bigN >= 3 then Add("fav", 0.7 + bigN / 30, bigN .. " times", "through the door of " .. DgName(big), "dg", big) end
    local first, last = {}, {}
    for _, e in ipairs(E) do local d = DayOf(e.t) first[d] = min(first[d] or e.t, e.t) last[d] = max(last[d] or 0, e.t + (e.kind == "run" and e.len or 0)) end
    local long, longS = nil, 0
    for d, a in pairs(first) do local h = last[d] - a if h > longS then long, longS = d, h end end
    if longS >= 2 * 3600 then Add("long", 0.75 + longS / 3600 / 30, One(longS / 3600) .. " hours", "from first to last on your longest day, " .. Day(first[long]), "idle") end
    local lvd = {}
    for _, e in ipairs(E) do if e.kind == "level" then lvd[DayOf(e.t)] = (lvd[DayOf(e.t)] or 0) + 1 end end
    local ld, ln = Top(lvd)
    if ld and ln >= 3 then Add("lvls", 0.75 + ln / 14, ln .. " levels", "in a single day, " .. Day(first[ld]), "level") end
    local z, zn = Top(land)
    if z and zn >= 5 then Add("land", 1 + zn / 14, zn .. " deaths", "in " .. Zone(z) .. ", more than any other land", "skull") end
    local c, cn = Top(class, function(q) return min(q[1], q[2]) >= 2 and q[1] + q[2] or 0 end)
    if c and cn > 0 then
        local nm = c:sub(1, 1) .. c:sub(2):lower() .. "s"
        Add("rival", 0.9 + cn / 12, class[c][1] .. " to " .. class[c][2], "is the score between you and " .. nm:lower(), "class", c)
    end
    if n.quest >= 10 then
        local d, q = Top(day, function(v) return v.quest end)
        Add("quest", 0.8 + q / 16, q .. " quests", "handed in on one day, " .. Day(d * 86400), "quest")
    end
    if (db.bestStreak or 0) >= 3 and n.kill > 0 then Add("streak", 0.6 + db.bestStreak / 6, db.bestStreak .. " in a row", "is your best killing streak", "sword") end
    if (db.flights or 0) >= 10 then Add("air", 0.6 + db.flights / 90, Plural(db.flights, "flight"), "and nobody looks at the view", "wings") end
    if n.land >= 5 then Add("lands", 0.7 + n.land / 30, Plural(n.land, "land"), "seen in " .. Plural(S.days, "day"), "world") end
    local idle, since = 0, nil
    for i = 1, 400 do local r = Life and Life.Row and Life.Row(i) if not r then break end idle, since = idle + (r.idle or 0), since or r.t0 end
    if idle > 5400 and since then Add("idle", 0.9 + idle / 3600 / 6, One(idle / 3600) .. " hours", "spent standing still since " .. Day(since), "idle") end
    table.sort(F, function(p, q) if p.s ~= q.s then return p.s > q.s end return p.id < q.id end)
    local dead, i = 0, 1 -- one page isn't an obituary: two of the deaths at the most
    while F[i] do
        local d = F[i].id == "ghost" or F[i].id == "land" or F[i].id == "healer"
        if d then dead = dead + 1 end
        if d and dead > 2 then table.remove(F, i) else i = i + 1 end
    end
    return F
end

-- Its shots, onto the end of the running order (FilmPlan.lua).
function W.Ending(db, S, Adv, Shot, End, Cue)
    local F = W.Facts(db)
    S.F = F
    -- it all runs back to the first day, and then goes by once more
    local s = Shot("life", { ev = {} })
    local u = Adv(0)
    local function Key(t) S.keys[#S.keys + 1] = { u, t } end
    Key(S.t1)
    Cue(u + 0.2, "whoosh", 1)
    u = Adv(1.7) Key(S.t0)
    u = Adv(0.9) Key(S.t0)
    s.go = u
    Cue(u, "gong", 0.8)
    local BASE = { kill = 0.13, run = 0.17, level = 0.32, quest = 0.045, death = 0.05, land = 0.10 }
    local plan, full, t, was = {}, 0, S.t0, {}
    for _, e in ipairs(S.E) do
        if BASE[e.kind] and e.px then
            local d = (e.t - t) / 86400
            local q = d > 1.6 and 0.6 + 0.35 * log(d) or d * 0.42
            plan[#plan + 1] = { e, q, BASE[e.kind] + (e.kind == "run" and was[e.dg] and e.t - was[e.dg] < 86400 and 0.16 or 0), d > 1.6 }
            if e.kind == "run" then was[e.dg] = e.t end
            full, t = full + q + plan[#plan][3], e.t
        end
    end
    local k = Clamp(full, min(14, 4 + #plan * 0.25), 18.5) / max(1, full)
    t = S.t0
    local n = {}
    for i, p in ipairs(plan) do
        local e, q = p[1], p[2] * k
        if p[4] then
            for j = 1, 12 do local g = j / 12 S.keys[#S.keys + 1] = { u + q * g, Mix(t, e.t, g * g * (3 - 2 * g)) } end
        end
        u = Adv(q) Key(e.t)
        t = e.t
        if e.kind == "run" then n[e.dg] = (n[e.dg] or 0) + 1 end
        s.ev[i] = { e = e, u = u, kind = e.kind, dg = e.dg, n = e.dg and n[e.dg], x = e.px, y = e.py }
        if e.kind == "run" then Cue(u, "bump", 0.55) elseif e.kind == "kill" then Cue(u, "hit", 0.35) elseif e.kind == "level" then Cue(u, "ding", 0.6) end
        u = Adv(p[3] * k)
    end
    Key(S.t1)
    s.done = u + 0.35
    Cue(s.done, "gong", 1) Cue(s.done, "boom", 0.8)
    u = Adv(3.0)
    End(s)
    Key(S.t1)
    for _, id in ipairs({ "miles", "monsters", "clock" }) do
        if F[id] then
            s = Shot(id, { f = F[id] })
            Cue(u, "whoosh", 0.9) Cue(u + 1.75, "gong", 0.8) Cue(u + 1.75, "boom", 0.7)
            for i = 1, 8 do Cue(u + 0.2 + i * 0.19, id == "monsters" and "bump" or "drum", 0.35 + 0.05 * i) end
            u = Adv(3.7)
            End(s)
        end
    end
    s = Shot("poster", { f = F })
    Cue(u, "boom", 0.9)
    for i = 1, 6 do Cue(u + 0.7 + i * 0.42, "bump", 0.6) end
    Cue(u + 3.9, "gong", 1)
    u = Adv(9.5)
    End(s)
    Key(S.t1)
end

local ROWS = { { "land", "lands seen" }, { "run", "dungeon runs" }, { "boss", "bosses" }, { "quest", "quests" }, { "kill", "kills" } }
function Draw.life(s, a)
    local U, S = W.t, W.S
    Vign(0.5)
    local start = Ease(a / 0.5)
    local fin = U - s.done
    -- the world is dark until you've set foot there
    local seen = {}
    for _, p in ipairs(s.ev) do if p.kind == "land" and U >= p.u then seen[p.e.z] = p.u end end
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.015, 0.015, 0.03, 0.62 * start)
    for z, at in pairs(seen) do
        local q, r = SHAPE[z], Plan.Rect(z)
        if q and r then
            local b = U - at
            local x, y, w, h = X(r.x + r.w / 2), Y(r.y + r.h / 2), r.w * (X(1) - X(0)), r.h * (Y(1) - Y(0))
            local k = 1.04 + 0.35 * exp(-b * 8)
            local f = Ease(b / 0.15)
            Tex("h0", D.MaskArt(z), x, y, w * 1.12, h * 1.14, 1, 0.75, 0.3, (0.45 + 0.35 * exp(-b * 2)) * f)
            LandAt(z, x, y, w * k, h * k, f)
            if b < 1 then Tex("h6", LAND .. z, x, y, w * k, h * k, 1, 0.75, 0.3, 0.4 * (1 - b)) end
        end
    end
    if U < s.go then -- back to the first day
        local g = U - s.u0
        Streaks(-1, 0, 0.8 * sin(pi * C01(g / 1.7)))
        local t1, t2 = "THE WHOLE STORY", Plural(S.days, "day") .. ", once more from the top"
        Card(WW / 2, 0.8 * Ease((g - 0.35) / 0.15) * Ease((s.go - U) / 0.2), t1, 330, 74, t2, 382, 27)
        Slam(t1, WW / 2, 330, 74, GOLD, g - 0.4, s.go - s.u0 - 0.45, nil, OUT)
        Slam(t2, WW / 2, 382, 27, INK, g - 0.75, s.go - s.u0 - 0.8, nil, OUT)
        Sky(1)
        return
    end
    -- what's happened by now
    local C0, last, dg, order = { land = 0, run = 0, boss = 0, quest = 0, kill = 0 }, {}, {}, {}
    for _, p in ipairs(s.ev) do
        local b = U - p.u
        if b < 0 then break end
        local x, y = X(p.x), Y(p.y)
        if C0[p.kind] then C0[p.kind] = C0[p.kind] + (p.kind == "kill" and p.e.x2 or 1) last[p.kind] = b end
        if p.kind == "run" then
            C0.boss, last.boss = C0.boss + p.e.bosses, b
            local q = dg[p.dg]
            if not q then q = { heat = 0 } dg[p.dg] = q order[#order + 1] = p.dg end
            q.n, q.b, q.x, q.y = p.n, b, x, y
            q.heat = q.heat + exp(-b / 0.75)
        elseif p.kind == "kill" then
            local z = 50 * (1 + 1.2 * exp(-b * 9))
            Tex("h2", FILM .. "sword", x, y - z * 0.475, z, z, 1, 1, 1, 0.95, 0, 1, 0, 1, (Rnd(p.e.t % 101) - 0.5) * 0.5)
            Glow("h6", x, y, 110, 1, 0.6, 0.2, 1 - b / 0.4)
        elseif p.kind == "death" then
            Tex("h2", SKULL, x, y, 20 * (1 + 1.4 * exp(-b * 9)), 20 * (1 + 1.4 * exp(-b * 9)), 1, 0.85, 0.8, 0.45 + 0.55 * exp(-b * 2))
        elseif p.kind == "quest" then
            Disc("h2", x + (Rnd(p.e.t % 313) - 0.5) * 22, y + (Rnd(p.e.t % 717) - 0.5) * 16, 6, 1, 0.82, 0.2, 0.9)
            Glow("h6", x, y, 46, 1, 0.85, 0.3, 1 - b / 0.35)
        elseif p.kind == "level" and b < 1.3 then
            local f = Ease(b / 0.1) * Ease((1.3 - b) / 0.5)
            Tex("h6", ART .. "beam", x, y - 200, 90, 460, 1, 0.82, 0.35, 0.85 * f)
            Crit(tostring(p.e.lvl or "UP"), x, max(150, y - 34), 46, "#ffe07a", b, 1.25, 26)
        end
    end
    -- a place you keep going back to swells, burns, and takes the light from everything round it
    table.sort(order)
    local hot
    for _, k in ipairs(order) do if dg[k].n >= 3 and dg[k].heat > (hot and dg[hot].heat or 1.7) then hot = k end end
    local dim = hot and Ease((dg[hot].heat - 1.7) / 0.7) or 0
    if dim > 0 then Rect("h4", WW / 2, SH / 2, WW, SH, 0.02, 0.015, 0.03, 0.55 * dim) end
    for pass = 1, 2 do
        for _, k in ipairs(order) do
            local q = dg[k]
            if (k == hot and dim > 0) == (pass == 2) then
                local heat = max(0, q.heat - 1)
                local size = min(76, 38 + 7 * sqrt(q.n)) + 30 * min(3, heat) + (fin > 0 and 16 * exp(-((fin - q.x / WW * 0.6) * 7) ^ 2) or 0)
                local lay = pass == 2 and "h5" or "h3"
                local x, y = q.x, q.y
                if pass == 2 then
                    x, y = Mix(x, Clamp(x, 130, WW - 130), dim), Mix(y, Clamp(y, 200, SH - 110), dim)
                    for i = 1, 8 do Tex("h4", ART .. "beam", x, y, 34, 420, 1, 0.5, 0.15, 0.22 * dim, 0, 1, 0, 1, i / 8 * pi + U * 0.6) end
                end
                if q.b < 0.5 then
                    Glow("h6", x, y, size * 2.6, 1, 0.65, 0.2, 0.7 * (1 - q.b / 0.5))
                    local m = size * (1 + 2 * Ease(q.b / 0.5))
                    Tex("h6", ART .. "ring", x, y, m, m, 1, 0.85, 0.45, 1 - q.b / 0.5)
                end
                local w = q.b < 0.7 and exp(-q.b * 7) * cos(q.b * 26) or 0
                Icon(lay, k, x, y, size * (1 + 0.28 * w), size * (1 - 0.22 * w))
                if q.n > 1 then
                    local big = pass == 2
                    if big then Say("×" .. q.n, x, y + size * 0.5 + 40, 40 + 3 * min(8, q.n), HEAT[Clamp(q.n - 1, 1, 6)], 1, 1 + 0.4 * exp(-q.b * 9), "c", nil, OUT)
                    elseif dim < 0.5 then Say("×" .. q.n, x + size * 0.36, y + size * 0.42, 18 + min(8, q.n), GOLD, 1, 1 + 0.4 * exp(-q.b * 9), "l", nil, OUT) end
                    if big then
                        local name = DgName(k):upper()
                        local wide = Width(name, 24) / 2 + 12
                        Say(name, Clamp(x, wide, WW - wide), max(SKYH + 30, y - size * 0.5 - 16), 24, INK, dim, 1, "c", nil, OUT)
                    end
                end
            end
        end
    end
    -- the count, in the sea between
    local rows = {}
    for _, r in ipairs(ROWS) do
        local total = r[1] == "boss" and S.F.bosses or S.F.n[r[1]] or 0
        if total > 2 then rows[#rows + 1] = r end
    end
    local dimmed = 1 - 0.6 * dim
    for i, r in ipairs(rows) do
        local y = 352 + (i - (#rows + 1) / 2) * 84
        local f = Ease((U - s.go - 0.08 * i) / 0.3) * dimmed
        Say(Comma(C0[r[1]]), 500, y, 50, GOLD, f, 1 + 0.18 * exp(-(last[r[1]] or 9) * 10) + (fin > 0 and 0.3 * exp(-abs(fin - 0.1 * i) * 9) or 0), "c", nil, OUT)
        Say(r[2], 500, y + 31, 18, INK, f, 1, "c", nil, OUT)
    end
    Sky(1)
end

local function Hero(s, a, y, f) -- the number and what it means
    local f0 = s.f
    local size = Fits(f0.big, 96)
    Card(WW / 2, 0.8 * Ease((a - 1.7) / 0.1) * f, f0.big, y, size, f0.line, y + 52, 29)
    Slam(f0.big, WW / 2, y, size, GOLD, a - 1.75, s.len - 1.8, nil, OUT)
    Slam(f0.line, WW / 2, y + 52, 29, INK, a - 2.05, s.len - 2.1, nil, OUT)
end
function Draw.miles(s, a) -- up and down the whole of Kalimdor, as often as you've walked it
    local U, S = W.t, W.S
    local f = Ease(a / 0.25) * Ease((s.len - a) / 0.25)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.02, 0.03, 0.42) Vign(0.5)
    local y0, y1, cx = Kalimdor()
    local n = s.f.times
    local g = Ease((a - 0.15) / 1.7) * n
    local x0, wide, top, bot = X(cx), 118, Y(y0) + 6, Y(y1) - 6
    local legs = min(n, 60)
    for i = 1, legs do
        local from = (i - 1) / legs * n
        local q = C01((g - from) / (n / legs))
        if q > 0 then
            local function Lane(m) -- its own way down the land, never quite the last one's
                local k = (i - 0.5) / legs - 0.5 + 0.03 * (Rnd(i * 31) - 0.5)
                return x0 + k * 2 * wide * (0.72 + 0.28 * sin(pi * m)) + 5 * sin(m * 4 + i * 2.1), Mix(top, bot, m)
            end
            local down, N = i % 2 == 1, 9
            for j = 1, N do
                local m0, m1 = (j - 1) / N, min(q, j / N)
                if m1 > m0 then
                    local ax, ay = Lane(down and m0 or 1 - m0)
                    local bx, by = Lane(down and m1 or 1 - m1)
                    Rect("top", (ax + bx) / 2, (ay + by) / 2, sqrt((bx - ax) ^ 2 + (by - ay) ^ 2) + 1, 3, 1, 0.5 + 0.35 * i / legs, 0.15, 0.85 * f * max(0.10, 1 - (g - from) / n * 5), -atan2(by - ay, bx - ax))
                end
            end
            if q < 1 then
                local x, y = Lane(down and q or 1 - q)
                Glow("top", x, y, 110, 1, 0.8, 0.4, f)
                Tex("over", ART .. "wings", x, y, 62, 62, 1, 1, 1, f, 0, 1, 0, 1, down and -pi / 2 or pi / 2)
            end
        end
    end
    Say("×" .. floor(g), 640, 250, 130, GOLD, f, 1 + 0.12 * exp(-(g % 1) * 6), "c", nil, OUT)
    Hero(s, a, 440, f)
end
function Draw.monsters(s, a) -- they rain down and pile up
    local U, S = W.t, W.S
    local f = Ease(a / 0.2) * Ease((s.len - a) / 0.25)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.03, 0.02, 0.03, 0.86) Vign(0.7)
    local g = C01((a - 0.1) / 1.75)
    local N = 190
    for i = 1, N do
        local lay = floor((i - 1) / 24) -- laid in rows, higher in the middle
        local px = (Rnd(i * 7) + Rnd(i * 11) + Rnd(i * 5)) / 3
        local x = Mix(-60, WW + 60, 0.5 + (px - 0.5) * 1.9)
        local hill = 1 - ((x - WW / 2) / 620) ^ 2
        local y = SH + 14 - lay * 26 * max(0.25, hill) - 18 * Rnd(i * 13)
        local b = a - 0.1 - i / N * 1.55
        if b > 0 then
            local k = C01(b / 0.32)
            local z = 58 + 30 * Rnd(i * 3)
            Tex(lay % 2 == 0 and "over" or "face", SKULL, x, Mix(y - 720, y, k * k) - 16 * abs(sin(C01((b - 0.32) / 0.2) * pi)), z, z, 0.75 + 0.25 * Rnd(i), 0.72 + 0.2 * Rnd(i), 0.66 + 0.2 * Rnd(i), f, 0, 1, 0, 1, (Rnd(i * 17) - 0.5) * 0.7 + (1 - k) * 3)
        end
    end
    if a < 1.8 then Say(Comma(s.f.n * Ease(g)), WW / 2, 262, 130, GOLD, f, 1 + 0.05 * sin(a * 40), "c", nil, OUT) end
    Hero(s, a, 240, f)
end
local function Dial(c, cx, cy, R, g, f) -- a day as a ring: midnight at the top, a bar for each hour
    Disc("mid", cx, cy, R * 2.06, 0.6, 0.45, 0.2, f)
    Disc("plate", cx, cy, R * 2.0, 0.06, 0.05, 0.09, f)
    for h = 0, 23 do
        local an = (h + 0.5) / 24 * 2 * pi - pi / 2
        local on = C01(g * 24 - h)
        local v = c.hour[h] / c.max * on
        local night = h < 6 or h >= 18
        local r0, len = R * 0.42, R * 0.5
        local w = R * 0.115
        Rect("icon", cx + cos(an) * (r0 + len / 2), cy + sin(an) * (r0 + len / 2), len, w, 1, 1, 1, 0.05 * f, -an)
        if v > 0 then
            local l = max(3, len * v)
            local p = h == c.peak
            Rect("over", cx + cos(an) * (r0 + l / 2), cy + sin(an) * (r0 + l / 2), l, w, p and 1 or night and 0.42 or 0.95, p and 0.82 or night and 0.55 or 0.7, p and 0.15 or night and 0.95 or 0.28, f, -an)
        end
    end
    Tex("face", FILM .. "moon", cx, cy - R * 0.25, R * 0.24, R * 0.24, 1, 1, 1, f)
    Tex("face", FILM .. "sun", cx, cy + R * 0.24, R * 0.28, R * 0.28, 1, 1, 1, f)
    for i, q in ipairs({ { 0, "12 AM" }, { 6, "6 AM" }, { 12, "12 PM" }, { 18, "6 PM" } }) do
        local an = q[1] / 24 * 2 * pi - pi / 2
        Say(q[2], cx + cos(an) * R * 1.23, cy + sin(an) * R * 1.13 + R * 0.05, max(13, floor(R * 0.1)), INK, f, 1, "c", nil, OUT)
    end
end
function Draw.clock(s, a)
    local U, S = W.t, W.S
    local f = Ease(a / 0.2) * Ease((s.len - a) / 0.25)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.02, 0.05, 0.86) Vign(0.6)
    local g = Ease((a - 0.15) / 1.55)
    local R = 152 * (0.8 + 0.2 * Ease(a / 0.3))
    Dial(s.f, WW / 2, 218, R, g, f)
    if g < 1 then local an = g * 2 * pi - pi / 2 Rect("top", WW / 2 + cos(an) * R * 0.5, 218 + sin(an) * R * 0.5, R, 4, 1, 0.9, 0.6, f, -an) end
    Hero(s, a, 528, f)
end

-- The page: who, when you play, what happened each day, and the most remarkable of the rest.
local function Art(x, art, px, py, z, f)
    local U = W.t
    if art == "dg" then Icon("over", x, px, py, z, nil, f)
    elseif art == "class" then ClassIcon(x, px, py, z * 0.74, f)
    elseif art == "skull" then Tex("over", SKULL, px, py, z, z, 1, 1, 1, f)
    elseif art == "healer" then Tex("over", ART .. "healer", px, py, z * 1.14, z * 0.57, 1, 1, 1, f)
    elseif art == "ghost" then Glow("add", px, py, z * 2, 0.35, 0.6, 1, 0.7 * f) Tex("over", SKULL, px, py - 3 * sin(U * 3), z * 0.9, z * 0.9, 0.6, 0.82, 1, 0.85 * f)
    elseif art == "sword" or art == "quest" or art == "level" then Tex("over", FILM .. art, px, py, z * 1.15, z * 1.15, 1, 1, 1, f)
    elseif art == "world" then Rect("plate", px, py, z * 0.98, z * 0.64, 0.6, 0.45, 0.2, f) World(px, py, z * 0.93, f)
    elseif art == "wings" then Tex("over", ART .. "wings", px, py, z * 1.05, z * (0.85 + 0.2 * sin(U * 9)), 1, 1, 1, f)
    else
        local i = ({ dice = "INV_Misc_Dice_01", friends = "Spell_Holy_PrayerofSpirit", met = "Ability_Hunter_MasterMarksman", idle = "Spell_Nature_Sleep" })[art]
        Rect("plate", px, py, z * 0.8, z * 0.8, 0.6, 0.45, 0.2, f)
        Tex("icon", "Interface\\Icons\\" .. i, px, py, z * 0.74, z * 0.74, 1, 1, 1, f, .07, .93, .07, .93)
    end
end
function Draw.poster(s, a)
    local U, S = W.t, W.S
    local F, n = s.f, s.f.n
    Rect("bg", WW / 2, 334, WW, 668, 0.035, 0.025, 0.02, 0.93) Tex("mul", ART .. "vignette", WW / 2, 334, WW, 668, 0, 0, 0, 0.7)
    local r, g, b = ClassRGB(S.class)
    local f = Ease(a / 0.25)
    ClassIcon(S.class, 50, 48, 54, f)
    Say(S.who:upper(), 92, 58, 46, HexOf(r, g, b), f, 1, "l", nil, OUT)
    local lv = S.shots[1].lv
    Say((lv and "Level " .. lv .. " " or "") .. S.class:lower() .. ", " .. Plural(S.days, "day"), WW - 24, 42, 24, INK, f, 1, "r", nil, OUT)
    Say(Day(S.t0) .. " to " .. Day(S.t1), WW - 24, 68, 18, DIM, f, 1, "r", nil, OUT)
    Rect("mid", WW / 2, 86, WW - 40, 1.5, 0.7, 0.53, 0.25, f)
    -- the ones you've just seen, down the left
    f = Ease((a - 0.3) / 0.3)
    Dial(F.clock, 168, 214, 92, 1, f)
    Say(Clock(F.clock.peak), 168, 374, 30, GOLD, f, 1, "c", nil, OUT)
    Say("your busiest hour", 168, 395, 17, INK, f, 1, "c", nil, OUT)
    local y = 440
    for _, id in ipairs({ "miles", "monsters" }) do
        if F[id] then
            Say(F[id].big:lower(), 168, y, 30, GOLD, f, 1, "c", nil, OUT)
            local line = F[id].line
            Say(line, 168, y + 21, Fits(line, 16, 300), INK, f, 1, "c", nil, OUT)
            y = y + 58
        end
    end
    -- the most remarkable of the rest
    for i = 1, min(6, #F) do
        local q = F[i]
        local c = a - 0.7 - i * 0.42
        if c > 0 then
            local x, yy = 498 + ((i - 1) % 2) * 322, 160 + floor((i - 1) / 2) * 125
            if #F <= 4 then yy = yy + (#F <= 2 and 125 or 55) end
            if i == #F and #F % 2 == 1 and #F < 6 then x = 659 end
            local k = 1 + 0.35 * exp(-c * 11)
            Rect("mid", x, yy, 310, 113, 0.55, 0.42, 0.2, 0.95 * Ease(c / 0.08)) Rect("mid", x, yy, 307, 110, 0.085, 0.06, 0.04, 1 * Ease(c / 0.08))
            Glow("add", x, yy, 420, 1, 0.7, 0.25, 0.7 * (1 - c / 0.35))
            Art(q.x, q.art, x - 113, yy, 74 * k, 1)
            Say(q.big, x - 66, yy - 2, Fits(q.big, 36, 206), GOLD, 1, 1, "l", nil, OUT)
            local l1, l2 = q.line, nil -- two lines when it's long
            if Width(l1, 17) > 208 then
                local m = 0
                for p in l1:gmatch("()%s") do if Width(l1:sub(1, p - 1), 17) <= 208 then m = p end end
                l1, l2 = q.line:sub(1, m - 1), q.line:sub(m + 1)
            end
            Say(l1, x - 66, yy + 21, 17, INK, 1, 1, "l", nil, OUT)
            if l2 then Say(l2, x - 66, yy + 41, Fits(l2, 17, 212), INK, 1, 1, "l", nil, OUT) end
        end
    end
    -- day by day, all of it
    f = Ease((a - 3.7) / 0.3)
    if f > 0 then
        local KIND = { { "run", "dungeon runs", 0.45, 0.6, 1 }, { "quest", "quests", 1, 0.82, 0.15 }, { "kill", "kills", 0.95, 0.42, 0.15 } }
        local x0, x1, base = 40, WW - 40, 642
        local step, up = (x1 - x0) / S.days, 1
        for _, d in pairs(F.day) do up = max(up, d.run + d.quest + d.kill) end
        Rect("mid", WW / 2, base + 1, x1 - x0, 1.5, 0.7, 0.53, 0.25, f)
        Say("Day by day", x0, 556, 19, GOLD, f, 1, "l", nil, OUT)
        local lx = 182
        for _, k in ipairs(KIND) do if n[k[1]] > 0 then Rect("icon", lx, 550, 12, 12, k[3], k[4], k[5], f) Say(k[2], lx + 12, 556, 16, INK, f, 1, "l", nil, OUT) lx = lx + 44 + Width(k[2], 16) end end
        for d = 0, S.days - 1 do
            local q = F.day[S.d0 + d]
            local grow = Ease((a - 3.9 - 0.03 * d) / 0.3)
            local yy = base
            if q and grow > 0 then
                for _, k in ipairs(KIND) do
                    local h = (q[k[1]] > 0 and max(5, q[k[1]] / up * 78) or 0) * grow
                    if h > 0 then Rect("icon", x0 + (d + 0.5) * step, yy - h / 2, max(3, step - 5), h, k[3], k[4], k[5], f) yy = yy - h end
                end
            end
            if S.days <= 40 and (d % 7 == 0) then Say(Day((S.d0 + d) * 86400), x0 + (d + 0.5) * step, 660, 13, DIM, f, 1, d == 0 and "l" or "c", nil, OUT) end
        end
    end
end
