-- Warpath: FilmFair
-- Your film's side shows (docs/how-it-works.md, "Your film"): three full-screen
-- scenes that tell one day in one go, beside the pinball. LUCKY ROLLS, a fruit
-- machine of the loot you won; the STRENGTH TESTER, a day of player kills; the
-- GRAVEYARD RUN, a day of deaths. Two of them a film at most, by what this
-- character did most. Each opens on the map: which day, why, and where.
local ADDON, ns = ...
local W, D, H, Pick = ns.Film, ns.ReplayDraw, ns.ReplayHud, ns.FilmPick
local kit = W.kit
local WW, SH, Rnd, C01, ART = D.W, W.SH, D.Rnd, D.C01, D.ART
local X, Y, Tex, Rect, Glow, Disc, Width, ClassRGB, HexOf = kit.X, kit.Y, kit.Tex, kit.Rect, kit.Glow, kit.Disc, kit.Width, kit.ClassRGB, kit.HexOf
local Mix, Ease, Back, Bar, Boxed, Item = kit.Mix, kit.Ease, kit.Back, kit.Bar, kit.Boxed, kit.Item
local Say, Slam = H.Say, H.Slam
local SKULL, HEAT, FILM, OUT, GOLD, INK = kit.SKULL, kit.HEAT, kit.FILM, kit.OUT, kit.GOLD, kit.INK
local sin, cos, pi, exp, floor, min, max, abs = math.sin, math.cos, math.pi, math.exp, math.floor, math.min, math.max, math.abs
local INTRO = 2.4 -- on the map first: which day, why, where
W.INTRO = INTRO

---------------------------------------------------------------------------
-- Which days
---------------------------------------------------------------------------
-- fewest in a day to be worth it, seconds for each, and for the rest of it; how much is a lot
local KIND = { slots = { least = 5, each = 1.45, rest = 2.7, lot = 7 }, striker = { least = 5, each = 0.75, rest = 3, lot = 5 }, ghost = { least = 5, each = 0.8, rest = 3.2, lot = 5 } }
local MOST = 2 -- in a film
local LINES = { "I kept your spot.", "Same time tomorrow?", "You know the way by now." }

function W.Fairs(db, E, cut)
    local days = { slots = {}, striker = {}, ghost = {} }
    local function Put(kind, t, e)
        local d = Pick.DayNo(t)
        local l = days[kind][d]
        if not l then l = { day = d, count = 0, told = 0 } days[kind][d] = l end
        l.count = l.count + (e.x2 or 1)
        e.t = t
        l[#l + 1] = e
        for _, c in ipairs(cut) do -- shown blow by blow in a scene of its own
            if t >= c.t0 and t <= c.t1 and (c.form == "hunt" or c.form == "montage" or c.form == "journey" or c.form == "beating") then
                l.told = l.told + 1
                if c.form == "beating" then l.bad = true end
                break
            end
        end
    end
    for _, e in ipairs(E) do
        if e.z and e.px and (e.kind == "kill" or e.kind == "death") then
            Put(e.kind == "kill" and "striker" or "ghost", e.t, { n = e.n, c = e.c, pvp = e.pvp, x2 = e.kind == "kill" and e.x2, place = W.Zone(e.z), px = e.px, py = e.py })
        end
    end
    for _, d in ipairs(db.deeds or {}) do
        if d.k == "roll" and d.roll and d.item then
            local q, name = W.Link(d.item)
            local tex = d.id and W.IconOf(d.id)
            local x, y
            if d.dg and Pick.DOOR[d.dg] then x, y = W.At(d.dg) end
            if tex and name and x then Put("slots", d.t, { roll = d.roll, icon = tex, q = q, n = name, place = W.DgName(d.dg), px = x, py = y }) end
        end
    end
    local all = {}
    for kind, by in pairs(days) do
        local K, best, top = KIND[kind], nil, 0
        for _, l in pairs(by) do
            top = max(top, l.count)
            -- a day told already is worth less; one with a bad day's scene has had its graveyard
            l.v = l.count / K.lot * (1 - 0.4 * l.told / #l)
            if #l >= K.least and not l.bad and (not best or l.v > best.v or l.v == best.v and l.day < best.day) then best = l end
        end
        if best then best.kind, best.record = kind, best.count == top all[#all + 1] = best end
    end
    table.sort(all, function(p, q) if p.v ~= q.v then return p.v > q.v end return p.kind < q.kind end)
    local out = {}
    for _, l in ipairs(all) do
        if #out >= MOST then break end
        local kind = l.kind
        -- at the end of its day; after whatever scene is on then, if that isn't days long
        local t = l[#l].t + 1
        for _ = 1, 3 do for _, c in ipairs(cut) do if t >= c.t0 and t < c.t1 + 1 then t = c.t1 + 1 end end end
        if t - l[#l].t < 86400 then
            local where, n = {}, {}
            for _, e in ipairs(l) do if not n[e.place] then n[e.place] = 0 where[#where + 1] = { e.place, e.px, e.py } end n[e.place] = n[e.place] + 1 end
            table.sort(where, function(p, q) if n[p[1]] ~= n[q[1]] then return n[p[1]] > n[q[1]] end return p[1] < q[1] end)
            local list = {}
            for i, e in ipairs(l) do list[i] = e end
            local most = kind == "slots" and 6 or 12
            while #list > most do -- the least of the loot; of the rest, the earliest
                local wi = 1
                if kind == "slots" then for i, r in ipairs(list) do if r.q * 100 + r.roll < list[wi].q * 100 + list[wi].roll then wi = i end end end
                table.remove(list, wi)
            end
            local K = KIND[kind]
            local names = where[1][1] .. (where[2] and ", " .. where[2][1] or "") .. (where[3] and (#where == 3 and ", " .. where[3][1] or " and " .. #where - 2 .. " more") or "")
            out[#out + 1] = { form = "fair", kind = kind, list = list, count = l.count, record = l.record, where = where, names = names, last = l[#l].t,
                t0 = t, t1 = t, all = {}, each = K.each * (l.told > #l / 2 and kind == "striker" and 0.8 or 1), rest = K.rest }
        end
    end
    return out
end

local WORDS = { slots = { "ROLLS WON IN ONE DAY", "your luckiest" }, striker = { "KILLS IN ONE DAY", "your bloodiest" }, ghost = { "DEATHS IN ONE DAY", "your deadliest" } }
-- FilmPlan.lua lays it out from u on: what it's called, how long it is, and its cues
function W.FairShot(s, c, u, Cue)
    local w = WORDS[c.kind]
    c.day = W.DayAt(c.last)
    s.kind, s.c, s.list, s.where = c.kind, c, c.list, c.where
    s.title = c.count .. " " .. w[1]
    s.sub = "Day " .. c.day .. (c.record and ", " .. w[2] or "") .. ": " .. c.names
    s.end1, s.end2 = c.kind == "striker" and "DAY " .. c.day or c.kind == "ghost" and "Day " .. c.day .. (c.record and ", " .. w[2] or "") or s.title, c.record and w[2] or c.names
    s.line = LINES[c.day % #LINES + 1]
    local n = #c.list
    local L = c.rest + c.each * n
    s.play = L
    local function Kit(at, k, v, len, fade) Cue(at, "kit", { k, v, len, fade or 300 }) end
    Cue(u + 0.35, "land", 1)
    for i = 1, min(3, #c.where) do Cue(u + 0.35 + (i - 1) * 0.3, "ring", i) end
    u = u + INTRO
    Cue(u, "whoosh", 0.8)
    if c.kind == "slots" then
        local st = (L - 2.6) / n
        for i, e in ipairs(c.list) do
            local t, hot = u + 0.6 + (i - 1) * st, e.roll >= 90
            Kit(t + 0.12, 991, .6)
            for j = 0, 6 do Kit(t + 0.2 + 0.06 * j, 869, .3) end
            for k = 0, 2 do Kit(t + 0.36 + 0.14 * k, 981, .7) end
            for k = 0, hot and 4 or 2 do Kit(t + 0.66 + 0.12 * k, 120, .5) end
            if hot then Kit(t + 0.66, 888, .3, 1.2) end
        end
        Kit(u + L - 1.9, 618, .6)
    elseif c.kind == "striker" then
        local st = (L - 2.9) / n
        for i = 1, n do
            local t = u + 0.9 + (i - 1) * st
            Cue(t, "hit", 1) Cue(t + 0.02, "ring", max(1, min(5, 1 + floor(i * 5 / n))))
        end
        Kit(u + 0.9 + (n - 1) * st + 0.16, 6595, .8) Kit(u + 0.9 + (n - 1) * st + 0.2, 1440, .4)
    else
        local st = (L - 3.1) / n
        for i = 1, n do Cue(u + 1 + i * st, "bump", 0.7) end
        Kit(u + L - 1.9, 37, .4)
    end
    return INTRO + L
end
-- what there is to read in it, for FilmPace.lua: Hold(from, real seconds, film seconds)
function W.FairWords(s, Hold)
    local a, n = s.u0, #s.list
    Hold(a + 0.35, 0.4 + 0.042 * #(s.title .. s.sub), INTRO - 0.35, 0.7)
    a = a + INTRO
    if s.kind == "slots" then
        local st = (s.play - 2.6) / n
        for i, e in ipairs(s.list) do Hold(a + 0.6 + (i - 1) * st + 0.64, st - 0.66, st - 0.66) end
        Hold(a + s.play - 1.9, 1.6, 1.6)
    elseif s.kind == "striker" then
        local st = (s.play - 2.9) / n
        for i = 1, n do Hold(a + 0.9 + (i - 1) * st, st * 0.7, st * 0.7) end
        Hold(a + s.play - 2.1, 1.8, 1.8)
    else
        Hold(a + 0.1, 0.9, 0.9)
        Hold(a + s.play - 1.75, 1.5, 1.5)
    end
end

---------------------------------------------------------------------------
-- The scenes. a: seconds in, L long
---------------------------------------------------------------------------
local Full = {}
local function Stage(a, L, r, g, b) -- the dark, and slow beams behind it
    local up = Ease(a / 0.45) * Ease((L - a) / 0.35)
    Rect("h0", WW / 2, SH / 2, WW, SH, 0.03, 0.02, 0.02, 0.8 * up)
    for i = 1, 8 do Tex("h6", ART .. "beam", WW / 2, 330, 60, 900, r, g, b, 0.09 * up, 0, 1, 0, 1, i / 8 * pi + a * 0.22) end
    return up
end
-- LOOT: a fruit machine. The first reel is what fell, the other two your roll.
function Full.slots(s, a, L)
    local up = Stage(a, L, 0.7, 0.4, 1)
    local n = #s.list
    local step = (L - 2.6) / n
    local i = min(n, floor((a - 0.6) / step) + 1)
    local b = a - 0.6 - (i - 1) * step
    if a < 0.6 then i, b = 1, a - 0.6 end
    local e = s.list[i]
    local drop = 620 * (1 - Back(a / 0.5)) * -1
    local cx, cy = 440, 330 + drop
    local jolt = b > 0.62 and exp(-(b - 0.62) * 10) * sin(b * 60) * 5 or 0
    cx = cx + jolt
    Boxed("h1", "h2", cx, cy + 34, 500, 358, 0.5, 0.08, 0.06, up, 6)
    Rect("h2", cx, cy - 122, 500, 46, 0.86, 0.62, 0.2, up)
    Rect("h2", cx, cy + 170, 440, 60, 0.12, 0.06, 0.03, up)
    for j = 0, 13 do -- bulbs
        local on = (floor(a * 9) + j) % 3 == 0 or b > 0.62 and floor(a * 14) % 2 == 0
        Disc("h3", cx - 234 + j * 36, cy - 160, 20, 0.07, 0.04, 0.02, up) Disc("h4", cx - 234 + j * 36, cy - 160, 15, on and 1 or 0.45, on and 0.88 or 0.3, on and 0.4 or 0.12, up)
        if on then Glow("h6", cx - 234 + j * 36, cy - 160, 46, 1, 0.75, 0.3, 0.6 * up) end
    end
    Say("LUCKY ROLLS", cx, cy - 109, 34, "#5a1408", up, 1, "c", nil, "")
    local tens, ones = floor(e.roll / 10) % 10, e.roll % 10
    for r = 1, 3 do
        local x, stop = cx - 160 + (r - 1) * 160, 0.22 + r * 0.14
        Boxed("h3", "h3", x, cy + 14, 136, 172, 0.93, 0.88, 0.76, up, 5)
        local spin = b < stop
        for m = -1, 1 do
            local off = spin and ((b * 9 + m) % 3 - 1) * 78 or m * 118 + 16 * exp(-(b - stop) * 9) * cos((b - stop) * 30)
            local v = up * (spin and 0.75 or m == 0 and 1 or 0) * C01(((r == 1 and 62 or 58) - abs(off)) / 14)
            if v > 0.02 then
                if r == 1 then
                    local o = spin and s.list[(i + m + floor(b * 9)) % n + 1] or e
                    Item(x, cy + 14 + off, 74, o.icon, o.q, v)
                else
                    local d = spin and (floor(b * 27) + m * 3 + r) % 10 or (r == 2 and tens or ones)
                    Say(tostring(e.roll == 100 and not spin and (r == 2 and "10" or "0") or d), x, cy + 48 + off, 92, e.roll >= 90 and not spin and "#c02a10" or "#3a1c08", v, 1, "c", nil, "")
                end
            end
        end
    end
    -- the arm
    local pull = b < 0.2 and Ease(b / 0.2) or exp(-(b - 0.2) * 6)
    if a < 0.6 then pull = 0 end
    local hx, hy = cx + 292, cy - 70 + 120 * pull
    Bar("h3", cx + 256, cy + 30, hx, hy, 20, 0.07, 0.04, 0.02, up) Bar("h4", cx + 256, cy + 30, hx, hy, 12, 0.75, 0.75, 0.8, up)
    Disc("h4", hx, hy, 50, 0.07, 0.04, 0.02, up) Disc("h5", hx, hy, 42, 0.85, 0.15, 0.1, up) Disc("h5", hx - 8, hy - 8, 12, 1, 0.7, 0.6, up)
    if b > 0.64 then
        Say(e.place, cx, cy + 191, 19, INK, up, 1, "c", nil, OUT)
        Say(e.n, cx, cy + 167, kit.Fits(e.n, 24, 424), W.QUAL[e.q] or INK, up, 1 + 0.25 * exp(-(b - 0.64) * 9), "c", nil, OUT)
        for j = 1, e.roll >= 90 and 26 or 10 do -- it pays out
            local q = b - 0.64 - 0.012 * j
            if q > 0 then
                local vx = (Rnd(j * 3 + i) - 0.5) * 420
                Disc("h7", cx + vx * q, cy + 218 - 130 * q + 520 * q * q, 17, 0.07, 0.04, 0.02, up) Disc("h7", cx + vx * q, cy + 218 - 130 * q + 520 * q * q, 13, 1, 0.82, 0.25, up)
            end
        end
    end
    -- what's won, stacked up on the right
    Say("Won so far", 868, 180, 24, GOLD, up, 1, "c", nil, OUT)
    for j = 1, i do
        if j < i or b > 0.7 then
            local g = j < i and 1 or Back((b - 0.7) / 0.2)
            local c, r = (j - 1) % 3, floor((j - 1) / 3)
            Item(804 + c * 64, 230 + r * 64, 48 * max(0.05, g), s.list[j].icon, s.list[j].q, up)
        end
    end
    local c = a - (L - 1.9)
    if c > 0 then Slam(s.end1, WW / 2, 86, 46, GOLD, c, 1.7, nil, OUT) end
end
-- PLAYER KILLS: the strength tester at the fair. Every kill hits it harder.
function Full.striker(s, a, L)
    local up = Stage(a, L, 1, 0.35, 0.1)
    local n = #s.list
    local step = (L - 2.9) / n
    local i = floor((a - 0.7) / step) + 1
    if a < 0.7 then i = 0 end
    i = min(n, i)
    local b = a - 0.7 - max(0, i - 1) * step
    local e = s.list[max(1, i)]
    local tx, base, top = 560, 566, 132
    local rise = 1 - Ease(a / 0.5)
    base, top = base + 600 * rise, top + 600 * rise
    Boxed("h1", "h2", tx, (base + top) / 2, 74, base - top, 0.55, 0.12, 0.08, up, 5)
    Rect("h3", tx, (base + top) / 2, 26, base - top - 24, 0.1, 0.05, 0.03, up)
    for j = 1, n do -- one mark for each
        local y = base - 40 - (base - top - 90) * j / n
        local on = i > j or i == j and b > 0.36
        Rect("h3", tx + 58, y, 28, 4, on and 1 or 0.5, on and 0.8 or 0.4, 0.2, up)
        Say(tostring(j), tx + 92, y + 9, on and 28 or 22, on and HEAT[min(6, 1 + floor(j * 5 / n))] or "#8a7a5c", up, 1, "c", nil, OUT)
    end
    -- the bell
    local rung = i == n and b > 0.36
    local sway = rung and 0.35 * sin((b - 0.36) * 34) * exp(-(b - 0.36) * 2.4) or 0
    Glow("h6", tx, top - 14, rung and 330 or 90, 1, 0.8, 0.3, up * (rung and exp(-(b - 0.36) * 1.2) or 0.3))
    Disc("h4", tx + 30 * sway, top - 14, 92, 0.07, 0.04, 0.02, up) Disc("h5", tx + 30 * sway, top - 14, 82, 0.95, 0.72, 0.2, up) Disc("h5", tx - 14 + 30 * sway, top - 28, 20, 1, 0.95, 0.7, up)
    -- the puck: up as far as the count, and down again
    local h = 0
    if i > 0 and b > 0.2 then
        local q = b - 0.2
        h = q < 0.18 and 1 - (1 - q / 0.18) ^ 2 or max(0, 1 - ((q - 0.18) / (i == n and 9 or 0.34)) ^ 2)
    end
    local py = base - 26 - (i == n and base - top - 62 or (base - top - 90) * i / n) * h
    if h > 0.05 then for j = 1, 5 do Glow("h6", tx, py + j * 16, 46 - 6 * j, 1, 0.5, 0.15, 0.6 * h * up) end end
    Rect("h4", tx, py, 58, 24, 0.07, 0.04, 0.02, up) Rect("h5", tx, py, 50, 17, 1, 0.8, 0.25, up)
    -- the plate, and the sword that comes down on it
    local px = 318
    Rect("h2", px + 98, base - 6, 300, 12, 0.07, 0.04, 0.02, up)
    local hit = i > 0 and b > 0.2 and exp(-(b - 0.2) * 8) or 0
    Rect("h3", px, base - 18 + 8 * hit, 120, 24, 0.07, 0.04, 0.02, up) Rect("h4", px, base - 18 + 8 * hit, 112, 17, 0.8, 0.2, 0.12, up)
    local swing = i == 0 and 1 or b < 0.2 and 1 - (b / 0.2) ^ 2 or C01((b - 0.34) / (step - 0.4))
    local an = Mix(0, 1.15, swing)
    Tex("h6", ART .. "beam", px, base - 60, 200, 120, 1, 0.8, 0.4, hit * up)
    Tex("h5", FILM .. "sword", px - 110 * sin(an), base - 118 - 60 * (1 - cos(an)) - 40 * swing, 220, 220, 1, 1, 1, up, 0, 1, 0, 1, an * 0.8)
    if hit > 0.03 then
        for j = 1, 16 do local q, d = b - 0.2, Rnd(j * 3 + i) * pi Glow("h6", px + cos(d) * 260 * q, base - 30 - sin(d) * 260 * q + 300 * q * q, 13, 1, 0.75, 0.3, hit) end
    end
    if i > 0 then
        local r, g, bb = ClassRGB(e.c)
        if b > 0.2 and e.n then Say(e.n, px, 300, 40, HexOf(r, g, bb), up * Ease((step * 1.02 - b) / 0.1 + (i == n and 1 or 0)), 1 + 0.5 * exp(-(b - 0.2) * 11), "c", nil, OUT) end
        if b > 0.2 and e.place then Say(e.place, px, 330, 20, INK, up * Ease((step * 1.02 - b) / 0.1 + (i == n and 1 or 0)), 1, "c", nil, OUT) end
        Say(i == 1 and "1 KILL" or i .. " KILLS", px, 226, 50 + min(24, 3 * i), HEAT[min(6, 1 + floor(i * 5 / n))], up, 1 + 0.2 * hit, "c", nil, OUT)
    end
    local c = a - (L - 2.1)
    if c > 0 then
        Slam(s.end1, 822, 330, 46, GOLD, c, 1.8, nil, OUT)
        Slam(s.end2, 822, 372, 26, INK, c - 0.3, 1.5, nil, OUT)
    end
end
-- DEATHS: a ghost, a graveyard, and a lot of stones to jump
function Full.ghost(s, a, L)
    local up = Ease(a / 0.4) * Ease((L - a) / 0.35)
    local n = #s.list
    local gap, x0 = 250, 300
    local step = (L - 3.1) / n
    local run = (a - 1.0) / step -- which stone he's over
    local stop = min(run, n + 0.55)
    local ground = 512
    Rect("h0", WW / 2, SH / 2, WW, SH, 0.05, 0.08, 0.16, up)
    for i = 1, 40 do Glow("h1", Rnd(i * 7) * WW, Rnd(i * 13) * 330, 4 + 5 * Rnd(i * 3), 0.8, 0.9, 1, up * (0.4 + 0.4 * sin(a * 3 + i))) end
    Glow("h1", 800, 140, 300, 0.5, 0.65, 1, 0.4 * up) Tex("h1", FILM .. "moon", 800, 140, 110, 110, 1, 1, 1, up)
    for i = 0, 7 do -- hills, slower than the ground
        local x = (i * 240 - stop * 60) % 1920 - 200
        Disc("h1", x, 560, 420, 0.07, 0.11, 0.2, up)
    end
    Rect("h2", WW / 2, ground + 62, WW, 124, 0.09, 0.14, 0.12, up) Rect("h2", WW / 2, ground + 2, WW, 5, 0.25, 0.4, 0.3, up)
    for i = 0, 24 do local x = (i * 53 + 17 * Rnd(i) - stop * gap) % 1220 - 80 Rect("h3", x, ground - 3, 3, 12 + 10 * Rnd(i * 3), 0.22, 0.38, 0.28, up, 0.3 * (Rnd(i * 9) - 0.5)) end
    local count = 0
    for i, e in ipairs(s.list) do
        local x = x0 + (i - stop) * gap
        if run >= i - 0.5 then count = i end
        if x > -120 and x < WW + 120 then
            local wob = run >= i and exp(-(run - i) * 5) * 0.12 * sin((run - i) * 30) or 0
            Rect("h3", x, ground - 38, 118, 80, 0.03, 0.04, 0.06, up, wob) Disc("h3", x, ground - 78, 118, 0.03, 0.04, 0.06, up)
            Rect("h4", x, ground - 38, 110, 78, 0.42, 0.47, 0.54, up, wob) Disc("h4", x, ground - 78, 110, 0.42, 0.47, 0.54, up)
            Tex("h5", SKULL, x, ground - 94, 32, 32, 0.75, 0.8, 0.9, 0.9 * up)
            local r, g, b = ClassRGB(e.c)
            local t = e.n or e.pvp and "A player" or "A monster"
            Say(t, x, ground - 44, min(21, floor(21 * 104 / Width(t, 21))), e.n and HexOf(r, g, b) or "#e8e8e8", up, 1, "c", nil, OUT)
            -- the place, over two lines if it's long
            local p1, p2 = e.place, nil
            if Width(p1, 18) > 104 and p1:find(" ") then p1, p2 = p1:match("^(.*) (%S+)$") end
            Say(p1, x, ground - 22, kit.Fits(p1, 18, 104), "#e4ebf5", up, 1, "c", nil, OUT)
            if p2 then Say(p2, x, ground - 4, kit.Fits(p2, 18, 104), "#e4ebf5", up, 1, "c", nil, OUT) end
        end
    end
    -- the Spirit Healer waits past the last one
    local hx = x0 + (n + 1.25 - stop) * gap
    if hx < WW + 200 then
        Glow("h4", hx, ground - 120, 380, 0.5, 0.75, 1, 0.5 * up)
        Tex("h5", ART .. "healer", hx, ground - 118 + 4 * sin(a * 3), 300, 150, 1, 1, 1, up)
        local c = a - (L - 1.75)
        if c > 0 then
            local t = Ease(c / 0.12) * up
            local w = Width(s.line, 28) + 44
            Rect("h5", hx, ground - 238, w + 5, 58, 0.75, 0.72, 0.6, t) Rect("h7", hx, ground - 238, w, 53, 0.04, 0.04, 0.05, t)
            Say(s.line, hx, ground - 228, 28, "#ffffff", t, 1 + 0.12 * exp(-c * 12), "c")
        end
    end
    -- you
    local f = run % 1
    local over = run > 0.5 and run < n + 0.5
    local air = over and sin(pi * C01((f < 0.5 and f + 0.5 or f - 0.5) / 1)) or 0
    local gx, gy = x0 - (run < 0 and -run * 160 or 0), ground - 34 - 118 * max(0, air) - 5 * abs(sin(a * 12)) * (over and 0 or 1)
    for i = 1, 9 do Glow("h6", gx - i * 17, gy + 10 + 7 * sin(a * 12 - i * 0.8) + 9 * i * air * 0.6, 78 - 7 * i, 0.4, 0.75, 1, (0.55 - 0.055 * i) * up) end
    Glow("h6", gx, gy, 150, 0.4, 0.75, 1, 0.8 * up)
    Tex("h7", SKULL, gx, gy, 72, 72, 0.75, 0.9, 1, up, 0, 1, 0, 1, -0.3 * air)
    Say(count == 1 and "1 DEATH" or count .. " DEATHS", WW / 2, 130, 62, "#9fd4ff", up * Ease((run - 0.4) / 0.2), 1 + 0.25 * exp(-((run - 0.5) % 1) * 7) * (run < n + 0.5 and 1 or 0), "c", nil, OUT)
    Say(s.end1, WW / 2, 172, 24, INK, up, 1, "c", nil, OUT)
end

-- On the map first: the places light up one after the other under the day and the reason
local MARK = { slots = ART .. "die", striker = FILM .. "sword", ghost = SKULL }
local BAND = { 520, 215, 370 } -- where the words can go, best first
local function Intro(s, a)
    if not s.y then -- clear of the places it's about
        local least
        for _, y in ipairs(BAND) do
            local n = 0
            for _, w in ipairs(s.where) do if abs(Y(w[3]) - y) < 105 then n = n + 1 end end
            if not least or n < least then least, s.y = n, y end
        end
    end
    local y0 = s.y
    local out = Ease((INTRO + 0.35 - a) / 0.35)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.015, 0.02, 0.5 * Ease(a / 0.4) * out)
    kit.Vign(0.45)
    kit.Pins(nil, true)
    if W.DayAt(W.TimeAt(s.u0)) == s.c.day then kit.Sky(Ease((INTRO - a) / 0.3)) end -- told a day late, the sky would say the wrong one
    for i, w in ipairs(s.where) do
        local b = a - 0.35 - (min(i, 4) - 1) * 0.3
        if b > -0.15 then
            local x, y = X(w[2]), Y(w[3])
            local fall = b < 0 and -300 * (b / 0.15) ^ 2 or 0
            local size = 66 * (1 + 0.5 * exp(-max(0, b) * 9))
            Glow("top", x, y, 170, 1, 0.75, 0.3, (0.45 + 0.5 * exp(-max(0, b) * 5)) * out)
            if b > 0 then
                local q = (b / 1.1) % 1
                Tex("top", ART .. "ring", x, y, 50 + 170 * q, 50 + 170 * q, 1, 0.82, 0.35, (1 - q) * out)
            end
            local gold = s.kind == "slots"
            Tex("face", MARK[s.kind], x, y - (s.kind == "striker" and size * 0.475 or 4) + fall, size, size, 1, gold and 0.82 or 1, gold and 0.25 or 1, out)
        end
    end
    local size, small = kit.Fits(s.title, 62), kit.Fits(s.sub, 27)
    kit.Card(WW / 2, 0.8 * Ease((a - 0.3) / 0.15) * Ease((INTRO - a) / 0.25), s.title, y0 - 20, size, s.sub, y0 + 30, small)
    Slam(s.title, WW / 2, y0 - 20, size, GOLD, a - 0.35, INTRO - 0.4, nil, OUT)
    Slam(s.sub, WW / 2, y0 + 30, small, INK, a - 0.6, INTRO - 0.65, nil, OUT)
end
for kind, F in pairs(Full) do
    W.Draw[kind] = function(s, a)
        if a < INTRO + 0.45 then Intro(s, a) end
        if a > INTRO then F(s, a - INTRO, s.play) end
    end
end
