-- Warpath: FilmPace
-- How fast your film runs (docs/how-it-works.md, "Your film"). FilmPlan.lua
-- lays it out in film seconds; this says how many of them go by in a real one.
-- Joe, 2026-12-28: "I want to run it at 2x, but then when something happens I
-- want a pause to read it": between events it runs, and the speed button makes
-- it run faster; when words come up it slows down, at any speed, until they
-- can be read. The film's clock shows real time at 1x.
local ADDON, ns = ...
local W = ns.Film
local min, max, floor, exp = math.min, math.max, math.floor, math.exp
local FAST = 3 -- and never faster than this, or the eye loses it
local STEP = 0.05 -- the grid, in film seconds
-- It speeds up and slows down gently (Joe, 2026-12-28: "sometimes too slow, sometimes too fast"): it used to
-- brake for every line and dash to the next, a lurch every two seconds. This is the most it changes by in a
-- real second, as a share (e to the power of it).
local EASE = 0.8

-- how it runs with nothing to read, at 1x
local RUN = { open = 1, lapse = 1.75, stage = 1.1, zone = 1.3, montage = 1.25, crawl = 1.3, grind = 1.3, arrive = 1.1, trip = 1.5, life = 1.6, slots = 1.1, striker = 1.1, ghost = 1.2, miles = 1, monsters = 1, clock = 1, poster = 1 }

local function Read(...) -- real seconds for these words
    local n = 0
    for i = 1, select("#", ...) do n = n + #tostring(select(i, ...) or "") end
    return 0.4 + 0.042 * n
end

-- { from, to, speed, seconds it needs } for everything there is to read or follow: how fast it may run, at
-- most, all the while it's up
local function Words(S)
    local l = {}
    local function Hold(a, need, most, slow) -- up from a for most seconds of film; slow: it may run below 1 to be read
        if most <= 0 then return end
        l[#l + 1] = { a, a + most, max(slow or 1, most / need), need }
    end
    for n0, s in ipairs(S.shots) do
        local a, k, c = s.u0, s.kind, s.c
        if k == "open" then Hold(a + 0.8, 2.6, s.len - 0.9)
        elseif k == "stage" then
            Hold(a + 1, Read(s.name, s.sub), W.HOLD - 1)
            Hold(a + W.HOLD, 0.6, s.len - W.HOLD) -- the dive
        elseif k == "lapse" then
            local was = S.shots[n0 - 1]
            if was and (was.kind == "zone" or was.kind == "montage") then Hold(a, 0.85, 0.75, 0.88) end -- the camera back up
            for _, e in ipairs(s.ev) do
                if e.paint then Hold(e.u + 0.3, Read(W.DgName(e.dg), "BEST RUN"), 1.9)
                elseif e.kind ~= "run" then Hold(e.u, 0.75, 0.95) end
            end
        elseif k == "zone" or k == "montage" then
            for i, e in ipairs(s.list) do
                local n = s.list[i + 1]
                local most = n and n.u - (n.lead or 0) - e.u or 1.6
                -- the camera's big moves take their time at any speed, or they look like cuts (Joe, 2026-12-28)
                if e.mode then Hold(e.u - e.lead, e.lead, e.lead) elseif e.pan then Hold(e.u - 0.24, 0.24, 0.24) end
                if e.heal then
                    Hold(e.u, 0.7, 0.7)
                    Hold(e.u + e.go + e.fly, 9, max(0.3, e.healT - e.go - e.fly)) -- FilmPlan gave her line its time already
                elseif e.kind == "quest" or e.kind == "level" then Hold(e.u, 0.45 + 0.035 * #((e.words or "") .. (e.say or "")), most)
                else Hold(e.u, 0.45 + 0.014 * #((e.words or "YOU FALL") .. (e.n or "") .. (e.over and e.over .. "a double kill, read" or e.again and "again, once more" or "")) + ((e.broke or 0) > 1 and 0.42 or 0), most) end
            end
            if s.wide then Hold(s.wide + 0.25, Read(s.big, s.small), 2) end
        elseif k == "crawl" then
            Hold(a + 0.2, Read("ONE DAY", "four dungeons"), 1.6)
            for _, e in ipairs(s.list) do Hold(e.u + 0.3, Read(W.DgName(e.dg)) + 0.6, 2.2) end -- its name, and what's written on it
            Hold(s.done, Read("FOUR DUNGEONS IN ONE DAY", "4 runs, 30 bosses, 833 monsters dead"), a + s.len - s.done - 0.3)
        elseif k == "grind" then
            for i, e in ipairs(s.list) do Hold(e.u, i < 3 and 0.8 or 0.45, i < 3 and 0.8 or 0.45) end
            Hold(s.done, Read(s.title, "82 bosses, 8 hours inside"), a + s.len - s.done - 0.3)
        elseif k == "arrive" then Hold(a + 0.35, Read(s.name, s.sub), 1.7)
        elseif k == "trip" then
            local z, name = 0, {}
            for _, q in ipairs(s.e.trip.kills or {}) do
                name[q.a] = q.name
                if q.dice then -- a contested roll takes the time it takes, and then what fell
                    local v = 1 / s.rate
                    Hold(a + (q.a + q.diceAt) * v, q.dice.L, q.dice.L * v, 0.4)
                    if q.late and q.hold - q.late > 0.4 then Hold(a + (q.a + q.late + 0.2) * v, 1.2, (q.hold - q.late - 0.3) * v, 0.5) end
                end
            end
            for _, g in ipairs(s.e.trip.seg) do
                z = g.z
                if g.t == "kill" then Hold(a + g.a / s.rate, 0.25 + 0.025 * #((name[g.a] or "") .. (#s.e.bosses < 10 and "10:11 in" or "")), g.d * 0.78 / s.rate, 0.55)
                elseif g.t == "wipe" or g.t == "lvl" then Hold(a + g.a / s.rate, 0.7, g.d * 0.8 / s.rate, 0.6) end
            end
            Hold(a + z / s.rate + 0.3, Read(W.DgName(s.dg), "CLEARED", "14 bosses, 74 minutes"), max(0.4, s.len - z / s.rate - 0.35), 0.6)
        elseif k == "life" then
            Hold(a + 0.4, Read("THE WHOLE STORY", "43 days, once more from the top"), 2)
            Hold(s.done, 2.4, a + s.len - s.done)
        elseif s.play then W.FairWords(s, Hold)
        elseif k == "poster" then Hold(a, 4.5, s.len)
        elseif s.f and s.f.big then Hold(a + 1, 0.8 + Read(s.f.big, s.f.line), s.len - 1.3, 0.8) end
    end
    return l
end

-- The whole film's speed with the button at rate, a value every STEP of film.
local function Curve(S, rate)
    local v, at = {}, 1
    for i = 1, S.steps do
        while S.shots[at + 1] and (i - 1) * STEP >= S.shots[at + 1].u0 do at = at + 1 end
        v[i] = min(FAST, (RUN[S.shots[at].kind] or 1) * rate)
    end
    for _, q in ipairs(S.words) do
        for i = max(1, floor(q[1] / STEP) + 1), min(S.steps, floor(q[2] / STEP) + 1) do v[i] = min(v[i], q[3]) end
    end
    if rate > 1 and S.steady then -- no quicker than at 1x under a pop-up
        for i in pairs(S.steady) do if v[i] then v[i] = min(v[i], S.pace[1][i]) end end
    end
    for i = 2, S.steps do v[i] = min(v[i], v[i - 1] * exp(EASE * STEP / v[i - 1])) end
    for i = S.steps - 1, 1, -1 do v[i] = min(v[i], v[i + 1] * exp(EASE * STEP / v[i + 1])) end
    return v
end
-- Work it out once the film is laid out. S.pace: its curve for each speed of the button
function W.Pace(S)
    S.steps = floor(S.len / STEP) + 2
    S.words, S.steady, S.pace = Words(S), nil, {}
    S.pace[1] = Curve(S, 1)
    S.clock = {}
    local c = 0
    for i = 1, S.steps do
        S.clock[i] = c
        c = c + STEP / S.pace[1][i]
    end
end
-- Film seconds in a real one at u, with the button at rate.
function W.Speed(u, rate, S)
    S = S or W.S
    local k = max(1, rate)
    local p = S.pace[k]
    if not p then p = Curve(S, k) S.pace[k] = p end
    return p[min(#p, max(1, floor(u / STEP + 0.5) + 1))] * min(1, rate)
end
function W.Steady(S, u, v) -- no quicker than at 1x from u to v
    S.steady = S.steady or {}
    for i = floor(u / STEP) + 1, floor(v / STEP) + 2 do S.steady[i] = true end
    S.pace = { S.pace[1] }
end
-- Real seconds from film second u to v with the button at rate; anything past most is just that.
function W.Until(u, v, rate, most)
    if v - u > most * FAST then return most end
    local t = 0
    while u < v and t < most do
        local d = min(STEP, v - u)
        t, u = t + d / W.Speed(u, rate), u + d
    end
    return t
end
-- Real seconds at 1x up to film second u, and back.
function W.Clock(u)
    local c = W.S.clock
    local q = min(#c - 1.001, max(0, u / STEP)) + 1
    local i = floor(q)
    return c[i] + (c[i + 1] - c[i]) * (q - i)
end
function W.AtClock(t)
    local c = W.S.clock
    local a, b = 1, #c
    while b - a > 1 do local m = floor((a + b) / 2) if c[m] <= t then a = m else b = m end end
    return min(W.S.len, max(0, (a - 1 + (t - c[a]) / max(1e-6, c[b] - c[a])) * STEP))
end
