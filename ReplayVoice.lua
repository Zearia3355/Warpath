-- Warpath: ReplayVoice. What a replay says between and around the fights: the
-- trip you're on, where you've come to, and a dry remark when nothing much is
-- happening. (Joe, 2026-12-22: the Announcer with Dry Wit.) Fights, dungeons
-- and battlegrounds have words of their own and are left alone.
--
-- Every line is settled before the replay starts: what it says (only what had
-- happened by that moment), how long it takes to read, and where on the screen
-- it stands clear of you. ReplayHud.lua draws them.
local ADDON, ns = ...
local Plan = ns.ReplayPlan
local V = {}
ns.ReplayVoice = V
local floor, max, min, abs, sqrt, huge = math.floor, math.max, math.min, math.abs, math.sqrt, math.huge
local MID = "  \194\183  "
local TIMES = " \195\151"
local GOLD, BLUE, RED, GREEN = "#ffd100", "#8fd3ff", "#ff6a5c", "#7dff9b"

local function N(n, one) return n .. " " .. (n == 1 and one or one .. "s") end
local function Zone(z) return ns.MapName(z) end
local function Dur(s)
    local m = floor(s / 60 + 0.5)
    if m < 60 then return N(m, "minute") end
    return floor(m / 60) .. "h " .. ("%02d"):format(m % 60) .. "m"
end
local function Words(t) return select(2, (t or ""):gsub("%S+", "")) end

---------------------------------------------------------------------------
-- What was known at a moment
---------------------------------------------------------------------------

-- Real seconds at 2x for every moment of the plan, and back.
local function Clock2(S)
    local u, r, dt, A, B = 0, 0, 1 / 30, { 0 }, { 0 }
    while u < S.len do
        u, r = u + dt * Plan.EffectiveRate(S, u, 2), r + dt
        A[#A + 1], B[#B + 1] = u, r
    end
    local function Look(from, to, v)
        local lo, hi = 1, #from
        if v <= from[1] then return to[1] end
        if v >= from[hi] then return to[hi] + (v - from[hi]) end
        while hi - lo > 1 do
            local m = floor((lo + hi) / 2)
            if from[m] <= v then lo = m else hi = m end
        end
        return to[lo] + (to[hi] - to[lo]) * (v - from[lo]) / max(1e-9, from[hi] - from[lo])
    end
    return function(x) return Look(A, B, x) end, function(x) return Look(B, A, x) end
end

local function Facts(S, u)
    local start = S.st[1].p[1][3]
    local f = { S = S, u = u, t = Plan.Time(S, u), start = start, k = 0, d = 0, form = {}, cls = {}, zk = 0, zd = 0, vs = {}, life = start, last = start }
    for _, m in ipairs(S.maps) do if m.u <= u + 0.02 then f.z = m.z end end
    for _, e in ipairs(S.ev) do
        if e.u >= u then break end
        if e.kind == "kill" then
            f.k, f.form[#f.form + 1] = f.k + 1, true
            if e.c then f.cls[e.c] = (f.cls[e.c] or 0) + 1 end
            if e.z == f.z then f.zk = f.zk + 1 end
        else
            f.life = e.t
            if e.kind == "death" then
                f.d, f.form[#f.form + 1] = f.d + 1, false
                if e.z == f.z then f.zd = f.zd + 1 end
            end
        end
        if e.kind ~= "fall" then f.last = e.t end
        if e.key and e.n then f.vs[e.key] = { n = e.n, k = e.vk or 0, d = e.vd or 0 } end
    end
    for _, e in ipairs(S.deeds) do
        if (e.kind == "run" or e.kind == "bg") and e.u < u then f.ran = true end -- those have fights of their own
    end
    local walked, rode = Plan.Gone(S, f.t)
    f.foot, f.ride = walked / 1760, rode / 1760
    return f
end

-- How you'd been moving in the last ten minutes: "circles" (a long way inside
-- a small patch), "still" (minutes on one spot), or nil when neither is clear.
local function Mood(S, t, since)
    local len, x0, y0, x1, y1 = 0, huge, huge, -huge, -huge
    local from, t0, was, still = max(since, t - 600), nil, nil, 0
    for _, s in ipairs(S.st) do
        if s.k ~= "f" and s.k ~= "g" and not s.deck and s.p[#s.p][3] >= from and s.p[1][3] <= t then
            for _, q in ipairs(s.p) do
                if q[3] >= from and q[3] <= t then
                    t0 = t0 or q[3]
                    if was then
                        local d = Plan.Dist(q, was)
                        if d > 700 then len, x0, y0, x1, y1, t0, d = 0, huge, huge, -huge, -huge, q[3], 0 end
                        len = len + d
                        if q[3] - was[3] >= 100 and d < 60 then still = still + q[3] - was[3] end
                    end
                    x0, y0, x1, y1 = min(x0, q[1]), min(y0, q[2]), max(x1, q[1]), max(y1, q[2])
                    was = q
                end
            end
        end
    end
    if not was then return end
    local wide = max(1, sqrt((x1 - x0) ^ 2 + (y1 - y0) ^ 2))
    if still >= 420 and len < 900 then return "still" end
    if t - t0 >= 150 and len >= 500 and len / wide >= 3.2 and wide < 800 then return "circles" end
end
V.Mood = Mood

---------------------------------------------------------------------------
-- The words. A remark is about you, never about the way of travel, and
-- each is said once a replay (Joe, 2026-12-22).
---------------------------------------------------------------------------

local CLASS = { WARRIOR = "warrior", ROGUE = "rogue", MAGE = "mage", PRIEST = "priest", DRUID = "druid", HUNTER = "hunter", SHAMAN = "shaman",
    PALADIN = "paladin", WARLOCK = "warlock" }
local CREW = { "You know the way by now.", "Got a loyalty card yet?", "You're crew now.", "Your usual seat?", "Do you live up here?" }
local LATER = { "Where were we?", "Welcome back.", "Anyway." }
local MOOD = {
    circles = { "This tree looks familiar.", "Lost? Just say you're lost.", "Round and round we go." },
    still = { "Is anyone driving?", "Admiring the view.", "Blink twice if you're there." },
}

-- What a trip or a new zone says. lane "trip" stands near the middle and lands
-- as one piece; "title" has the top. big, small, and the remark (wit).
local function Cue(c, f, Once)
    local h = c.h
    if not h then
        local name = Zone(c.z):upper()
        local function Title(big, small, wit) return { lane = "title", big = big, small = small, wit = wit } end
        local recent = f.S.src.recent
        if c.open then
            local long = not recent and Plan.Time(f.S, f.S.over) - f.start >= 7200
            return Title(name, "No score yet", long and "Just a quick session, surely." or nil)
        end
        if c.stay >= 1200 and Plan.CITY[c.z] then return Title(name, Dur(c.stay) .. " in town", Once("So much for a quick stop.")) end
        if f.zk + f.zd > 0 then
            return Title("BACK IN " .. name, "Your score here: " .. f.zk .. " to " .. f.zd, c.nth >= 4 and Once("Maybe just move in.") or nil)
        end
        if c.told or c.nth > 1 then return end -- the trip has just said so, or there's nothing new to say
        return Title(name, "Zone " .. c.zones .. (recent and "" or " of the campaign"), c.stay < 420 and Once("Just passing through.") or nil)
    end
    if h.kind == "later" then return { lane = "trip", big = ns.ReplayHud.Span(h.gap):upper() .. " LATER", wit = Once(LATER) } end
    local way, soon = Zone(h.from) .. " to " .. Zone(h.to), c.away and c.away < 1800
    local first = c.first and "Just got here, and already leaving." or nil
    if h.kind == "hearth" or h.kind == "teleport" then
        return { lane = "trip", big = h.kind == "hearth" and "HEARTHSTONE" or "TELEPORTED", small = way,
            wit = first or c.here and c.here < 900 and Once("That was quick.") or soon and Once("Back so soon?") or nil }
    end
    local by = h.kind == "boat" and "SHIP" or "ZEPPELIN"
    local wit = first or c.town and Once("So much for a quick stop.")
        or c.no == 2 and (soon and Once("Back so soon?") or "Another one already?") or c.no > 2 and Once(CREW) or nil
    if c.pair then
        local town = c.town and ", with " .. Dur(c.town.stay) .. " in " .. Zone(c.town.z) or ""
        return { lane = "trip", big = by .. TIMES .. c.no .. " AND" .. TIMES .. c.pair, small = way .. " and back" .. town, wit = wit }
    end
    return { lane = "trip", big = c.no == 1 and "BY " .. by or by .. TIMES .. c.no, small = way, wit = wit }
end

local function Restless(f, Once)
    local m = Mood(f.S, f.t, f.last)
    local text = m and Once(MOOD[m])
    return text and { lane = "wit", text = text }
end

-- Something worth knowing in a quiet stretch, the first that's true and not
-- yet said: a fact and its remark. Has(key) is true once.
local QUIET = {
    function(f, Has)
        local s = f.t - f.life
        if s >= 3300 and f.k + f.d > 0 and Has("life") then return "ALIVE FOR " .. Dur(s), "Let's not jinx it.", GREEN end
    end,
    function(f, Has) if #f.form >= 5 and Has("form" .. floor(#f.form / 5)) then return f.form end end,
    function(f, Has)
        local best
        for _, v in pairs(f.vs) do
            if v.d >= 2 and v.d > v.k and (not best or v.d > best.d or v.d == best.d and v.n < best.n) then best = v end
        end
        if best and Has("rival") then return best.n:upper() .. " LEADS " .. best.d .. " TO " .. best.k, "Not that anyone's counting.", RED end
    end,
    function(f, Has)
        local m = floor(f.foot)
        if m >= 5 and Has("foot") then return m .. " MILES ON FOOT", "The boots want a word.", BLUE end
    end,
    function(f, Has)
        local c, n = nil, 0
        for k, v in pairs(f.cls) do if CLASS[k] and (v > n or v == n and k < c) then c, n = k, v end end
        if n >= 3 and Has("class") then return n .. " " .. CLASS[c]:upper() .. "S DOWN", "Something against " .. CLASS[c] .. "s?", GOLD end
    end,
    function(f, Has)
        if f.k + f.d == 0 and not f.ran and not f.S.stay and f.t - f.start > 1500 and Has("calm") then
            return Dur(f.t - f.start) .. ", NO PVP", "Everyone behaved.", BLUE
        end
    end,
    function(f, Has)
        local m = floor(f.ride)
        if m >= 2 and Has("ride") then return m .. " MILES BY AIR OR SEA", nil, BLUE end
    end,
    function(f, Has)
        local n = f.k + f.d
        if n < 3 or not Has("score" .. n) then return end
        return f.k .. " TO " .. f.d .. " SO FAR",
            f.k > f.d and Has("up") and "We'll call that winning." or f.k == f.d and Has("even") and "Perfectly balanced." or nil, GOLD
    end,
}

-- The end: the headline, and the line under it when there was no PvP.
function V.End(S)
    local L = S.ev[#S.ev]
    if L and L.k + L.d > 0 then return "FINAL SCORE" end
    local calm = #S.ev == 0
    for _, e in ipairs(S.deeds) do if e.kind == "run" or e.kind == "bg" then calm = false end end
    local n, had = 0, {}
    for _, m in ipairs(S.maps) do if not had[m.z] then n, had[m.z] = n + 1, true end end
    local foot = ("%.1f miles on foot"):format(Plan.Gone(S, 1e12) / 1760)
    return calm and (S.stay and "NO PVP HERE" or "NO PVP") or "THAT'S A WRAP", (S.stay and "" or N(n, "zone") .. MID) .. foot
end

---------------------------------------------------------------------------
-- How long, and where
---------------------------------------------------------------------------

-- Real seconds at 2x a card needs (place names are skimmed, a remark is
-- read), and what a fact with its remark gets.
local function Need(l) return ns.ReplayRead.Need(Words(l.big) + Words(l.wit), Words(l.small)) end
local function Want(l) return max(1.9, 1.2 + 0.25 * (Words(l.fact) + Words(l.text))) end

-- While a line is up the clock eases off, so it's read at leisure and not
-- flicked past (Joe, 2026-12-22: "Commentary shouldn't feel like flash cards").
-- { from, to, the most the clock may run at }, for Plan.EffectiveRate.
local function Reads(L)
    local out = {}
    for _, l in ipairs(L) do
        if l.lane ~= "form" then
            local say = Words(l.wit or l.text)
            local want = (say > 0 and 2.6 or 2.0) + 0.22 * (say + Words(l.big or l.fact)) + 0.1 * Words(l.small)
            out[#out + 1] = { l.u0, l.u1, max(0.8, min(2, (l.u1 - l.u0) / want)) }
        else
            out[#out + 1] = { l.u0, l.u1, max(0.8, min(2, (l.u1 - l.u0) / 2.6)) } -- the last five, won and lost
        end
    end
    return out
end

-- Too wide for one side of the screen: two lines, broken near the middle, at
-- a comma when there's one.
local function Fold(q, size, col, text, y, wide)
    if wide and ns.ReplayHud.Width(text, size) > wide then
        local at, best
        for i in text:gmatch("() ") do
            local d = abs(i - #text / 2) - (text:sub(i - 1, i - 1) == "," and 6 or 0)
            if not best or d < best then at, best = i, d end
        end
        if at then
            q[#q + 1] = { text:sub(1, at - 1), size, col, y }
            y, text = y + size * 1.12, text:sub(at + 1)
        end
    end
    q[#q + 1] = { text, size, col, y }
    return y
end

-- A message as lines about its own middle: { text, size, colour, y }, and half its height.
local function Lay(l, wide)
    local q, y = {}, 0
    if l.lane == "trip" then
        q[1] = { l.big, 42, GOLD, 0 }
        if l.small then y = Fold(q, 21, "#efe2c2", l.small, y + 31, wide) end
        if l.wit then y = Fold(q, 32, "#fff8e6", l.wit, y + 42, wide) end
    else
        if l.fact then q[1] = { l.fact, 34, l.col, 0 } end
        if l.text then y = l.fact and 42 or 0 q[#q + 1] = { l.text, 36, "#fff8e6", y } end
    end
    local top, bottom = -q[1][2] * 0.75, y + 8
    for _, x in ipairs(q) do x[4] = x[4] - (top + bottom) / 2 end
    return q, (bottom - top) / 2
end

-- Where it stands: one fixed spot near the middle that you, a jump's
-- pictures, a quest's words and any loot stay clear of all the while.
local ROWS = { 262, 215, 400, 440, 330, 485 }
local STAGE_W, STAGE_H = 1002, 622
local function Place(S, l, L)
    local boxes = {} -- what's in the way, a tenth of a second at a time: { x, y, half its width, half its height }
    local function Block(x, y, w, h) boxes[#boxes + 1] = { x, y, w, h } end
    for u = l.u0, l.u1, 0.1 do
        local cx, cy, cw = Plan.Shot(S, u)
        local k = STAGE_W / cw
        local function At(px, py) return STAGE_W / 2 + (px - cx) * k, STAGE_H / 2 + (py - cy) * k end
        local me = Plan.You(S, u)
        local big = me.h and me.h.kind ~= "spirit" and me.h.kind ~= "later"
        local x, y = At(me.x, me.y)
        Block(x, y - (big and 22 or 0), big and 44 or 24, big and 44 or 16)
        for _, h in ipairs(S.hops) do
            if Plan.Jump(h) and u >= h.u0 and u < h.u1 + 0.8 then
                local P = u < h.u0 + Plan.JUMP.land and h.A or h.B
                x, y = At(P[1], P[2])
                Block(x, y - 45, 60, 62)
            end
        end
        for _, d in ipairs(S.deeds) do
            if d.kind == "quest" and u > d.u - 0.1 and u < d.u + 2.4 then
                x, y = At(d.px, d.py)
                Block(x, y - 20, 140, 50)
            elseif (d.kind == "gear" or d.kind == "roll") and u > d.u - 0.1 and u < d.u + (d.dice and d.dice.L or 3.2) then
                Block(STAGE_W / 2, 1e4, 1e4, 1e4 - 420)
            end
        end
    end
    local titled
    for _, o in ipairs(L) do
        if (o.lane == "title" or o.lane == "form") and o.u0 < l.u1 and o.u1 > l.u0 then titled = true end
    end
    local best
    for i, y in ipairs(ROWS) do
        for side = -1, 1 do -- the middle is a touch better than either side
            local q, tall = Lay(l, side ~= 0 and 390 or nil)
            local half = 0
            for _, x in ipairs(q) do half = max(half, ns.ReplayHud.Width(x[1], x[2]) / 2) end
            local x = STAGE_W / 2 + side * (half + 62)
            local cost = i * 0.02 + (side ~= 0 and 0.07 + side * 0.001 or 0)
            local rim = y - tall < 250 and 222 or 20 -- the count and the names have the top corners
            if side ~= 0 and (x - half < rim or x + half > STAGE_W - rim) then cost = cost + 9 end
            if titled and y - tall < 185 then cost = cost + 9 end
            for _, b in ipairs(boxes) do
                if abs(b[1] - x) < half + b[3] and abs(b[2] - y) < tall + b[4] then cost = cost + 1 / 20 end
            end
            if not best or cost < best then best, l.lines, l.x, l.y = cost, q, x, y end
        end
    end
end

---------------------------------------------------------------------------
-- The script
---------------------------------------------------------------------------

-- The stretches where nothing has the stage: no fight, run, match, burst of
-- quests, loot or level-up.
local function Quiet(S)
    local busy, out, at = {}, {}, 0.35
    for _, e in ipairs(S.ev) do busy[#busy + 1] = { e.u - 0.45, e.u + (e.kind == "kill" and 1.6 or 1.95) } end
    for _, e in ipairs(S.deeds) do
        if e.kind == "gear" or e.kind == "roll" then busy[#busy + 1] = { e.u - 0.1, e.u + (e.dice and e.dice.L or 1.2) }
        elseif not e.quiet then busy[#busy + 1] = { e.u - 0.3, e.u1 + 0.1 } end
    end
    -- (the Spirit Healer has the word while you're with her)
    for _, h in ipairs(S.hops) do if h.kind == "spirit" and ns.ReplayHud.HEALS[h.nth or 1] then busy[#busy + 1] = { h.u0, h.u1 + 0.9 } end end
    busy[#busy + 1] = { S.over - 0.1, huge }
    table.sort(busy, function(a, b) return a[1] < b[1] end)
    for _, b in ipairs(busy) do
        if b[1] > at then out[#out + 1] = { at, b[1] } end
        at = max(at, b[2])
    end
    return out
end

-- What there is to say something about: { u, p (how much it matters), h (a
-- trip) or z (a zone) and what's known about it }, in order.
local function Cues(S, R)
    local cues, zones, been = {}, 0, {}
    for _, h in ipairs(S.hops) do
        if h.kind and h.kind ~= "spirit" then cues[#cues + 1] = { u = h.u0, stop = h.u1, h = h, p = 3 } end
    end
    for i, m in ipairs(S.stay and {} or S.maps) do -- on one zone's map there's no arriving
        if not been[m.z] then zones = zones + 1 end
        been[m.z] = (been[m.z] or 0) + 1
        local stay = (S.maps[i + 1] and S.maps[i + 1].t or Plan.Time(S, S.over)) - m.t
        cues[#cues + 1] = { u = max(m.u, 0.35), z = m.z, open = i == 1, nth = been[m.z], zones = zones, stay = stay,
            p = i == 1 and 4 or stay >= 1200 and Plan.CITY[m.z] and 3.5 or stay < 240 and 1 or 2 }
    end
    table.sort(cues, function(a, b) if a.u ~= b.u then return a.u < b.u end return a.p > b.p end)
    -- the number of each crossing; how long since you were last where a trip
    -- goes, and how long you'd stayed; the zones a trip has just named
    local ships, left, prev, trip = 0, {}, nil, nil
    for _, c in ipairs(cues) do
        local h = c.h
        if h and (h.kind == "zeppelin" or h.kind == "boat") then ships = ships + 1 c.no = ships end
        if h and h.kind ~= "later" then
            c.away = left[h.to] and h.B[3] - left[h.to]
            c.here = prev and prev.to == h.from and h.A[3] - prev.B[3]
            left[h.from], prev = h.A[3], h
        end
        if h then trip = h.to else c.told, trip = trip == c.z, nil end
    end
    -- from the third crossing on they go by fast: there and back is one message
    local i = 0
    while i < #cues do
        i = i + 1
        local c = cues[i]
        if (c.no or 0) >= 3 then
            local j = i + 1
            while cues[j] and not cues[j].no do j = j + 1 end
            local d = cues[j]
            local ok = d and d.h.to == c.h.from and d.h.u0 - c.h.u1 <= 3.2
            for _, e in ipairs(ok and S.ev or {}) do if e.u > c.h.u0 and e.u < d.h.u1 then ok = false end end
            if ok then
                c.pair, c.stop, c.p = d.no, d.h.u1, 5
                for k = j, i + 1, -1 do
                    local z = table.remove(cues, k)
                    if z.z and z.stay >= 1200 and Plan.CITY[z.z] then c.town = z end
                end
            end
        end
    end
    -- off on a trip before the first zone could be read: the trip opens
    local a, b = cues[1], cues[2]
    if a and b and a.open and b.h and b.h.kind ~= "later" and R(b.u) - R(a.u) < 1.35 then
        b.first, b.p = b.h.A[3] - S.st[1].p[1][3] < 900, 5 -- (and you had only just got there)
        table.remove(cues, 1)
    end
    return cues
end

-- The cues of a stretch, thinned until each has time to be read.
local function Thin(cues, w, R, U)
    local list = {}
    for _, c in ipairs(cues) do if c.u >= w[1] - 0.6 and c.u < w[2] - 0.5 then list[#list + 1] = c end end
    while true do
        local worst, wp
        for i, c in ipairs(list) do
            local nx, nn = list[i + 1], list[i + 2]
            local r, till = R(max(c.u, w[1])), nx and nx.u or w[2]
            if nx and nx.z and nx.p <= c.p and R(till) - r < 1.6 then
                -- an arrival can wait for the trip's words, when there's room after
                local later = U(r + 1.6)
                if R(nn and nn.u or w[2]) - R(later) >= 1.4 then nx.u, till = later, later end
            end
            if R(till) - r < 1.25 then -- the weaker of the two goes
                local j = nx and nx.p < c.p and i + 1 or i
                if not wp or list[j].p < wp then worst, wp = j, list[j].p end
            end
        end
        if not worst then return list end
        table.remove(list, worst)
    end
end

-- A breath between two messages: the later one waits, or the earlier one goes
-- sooner. What's only a place's name makes way.
local AIR = 0.9
local function Breathe(L)
    local i = 2
    while i <= #L do
        local p, l = L[i - 1], L[i]
        if l.u0 - p.u1 < AIR then
            if l.lane ~= "trip" and l.u1 - (p.u1 + AIR) >= (l.wit and 2.4 or 1.7) then l.u0 = p.u1 + AIR
            elseif l.lane == "title" and not l.wit then table.remove(L, i) i = i - 1
            elseif p.lane == "title" and not p.wit and l.u0 - AIR - p.u0 < 1.7 then table.remove(L, i - 1) i = max(1, i - 2)
            else p.u1 = min(max(p.u0 + 1.7, min(p.u1, l.u0 - (p.wit and 0.5 or AIR))), l.u0 - 0.1) end
        end
        i = i + 1
    end
end

-- The lines of a replay, in order: { u0, u1, lane, and its words }, lanes
-- "trip" and "wit" with their place (lines, x, y), "title" and "form" (the
-- last five fights) at the top.
function V.Build(S)
    local L = {}
    local R, U = Clock2(S)
    local said = {}
    local function Has(key) if not said[key] then said[key] = true return true end end
    local function Once(text) -- one remark, or the first of a list, not said yet
        if type(text) == "string" then return Has(text) and text or nil end
        for _, t in ipairs(text) do if Has(t) then return t end end
    end
    local function Put(l, u0, u1) l.u0, l.u1 = u0, u1 L[#L + 1] = l return u1 end
    local cues, lastQuiet = Cues(S, R), -99
    for _, w in ipairs(Quiet(S)) do
        local list, free, cur = Thin(cues, w, R, U), {}, w[1]
        for i, c in ipairs(list) do
            local u0, till = max(c.u, w[1]), list[i + 1] and list[i + 1].u or w[2]
            local l = Cue(c, Facts(S, u0), Once)
            if l then
                if u0 > cur then free[#free + 1] = { cur, u0 } end
                if l.wit and R(till) - R(u0) < Need(l) * 0.8 then l.wit = nil end -- no time to read it
                local want = max(Need(l), R(min(w[2], u0 + (l.wit and 3.3 or 2.3))) - R(u0), c.stop and R(c.stop) - R(u0) or 0)
                cur = Put(l, u0, min(till, U(R(u0) + want)))
            end
        end
        if w[2] > cur then free[#free + 1] = { cur, w[2] } end
        -- circling or standing about is over in a moment: it gets first pick of the time
        for n = #free, 1, -1 do
            local g = free[n]
            local r, stop = R(g[1]) + 0.1, R(g[2])
            while stop - r >= 1.9 do
                local l = Restless(Facts(S, U(r)), Once)
                if l then
                    local u1 = Put(l, U(r), U(min(stop, r + Want(l))))
                    free[n] = { g[1], l.u0 }
                    table.insert(free, n + 1, { u1, g[2] })
                    break
                end
                r = r + 0.05
            end
        end
        -- the rest of the stretch: something worth knowing, when there's time
        for _, g in ipairs(free) do
            local r, stop = R(g[1]), R(g[2])
            while stop - r >= 1.5 do
                r = r + (r - lastQuiet < 0.5 and 0.35 or 0.1)
                local room, f, l, long = stop - r, Facts(S, U(r)), nil, nil
                for _, make in ipairs(QUIET) do
                    local mine = {}
                    local fact, text, col = make(f, function(key) if Has(key) then mine[#mine + 1] = key return true end end)
                    if fact then
                        if type(fact) == "table" then l = { lane = "form", form = fact, big = "LAST 5 FIGHTS" } long = 2.3
                        else l = { lane = "wit", fact = fact, text = text, col = col } long = Want(l) end
                        if long <= room then break end
                        l = nil
                        for _, key in ipairs(mine) do said[key] = nil end -- no time to read it now: another try later
                    end
                end
                if l then
                    Put(l, U(r), U(r + long))
                    r = r + long
                    lastQuiet = r
                else r = r + 0.05 end
            end
        end
    end
    table.sort(L, function(a, b) return a.u0 < b.u0 end)
    Breathe(L)
    -- the top of the screen waits for a streak's headline to clear, and stays
    -- empty when the next thing leaves no time to read it
    for i = #L, 1, -1 do
        local l = L[i]
        if l.lane == "title" or l.lane == "form" then
            local u0 = l.lane == "form" and U(R(l.u0) + 0.6) or l.u0
            for _, e in ipairs(S.ev) do if e.kind == "kill" and (e.run or 0) > 1 and e.u < l.u0 then u0 = max(u0, e.u + 2.1) end end
            if u0 > l.u0 then
                l.u0 = u0
                if u0 >= l.u1 or R(l.u1) - R(u0) < 1.6 then table.remove(L, i) end
            end
        end
    end
    for _, l in ipairs(L) do if l.lane == "wit" or l.lane == "trip" then Place(S, l, L) end end
    return L
end

-- Give plan S its lines, and the spans its clock eases off for.
function V.Load(S)
    S.reads = nil -- the lines are timed on the plain clock
    S.lines = V.Build(S)
    S.reads = Reads(S.lines)
end
