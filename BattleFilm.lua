-- Warpath: BattleFilm
-- A battleground match as a film, "Through the Gates" (Joe picked it on
-- 2026-12-22 from three): the two sides' banners part as the gates open, the
-- camera goes to each flag as it falls and says who took it, and the banners
-- close on the result. Played in two places:
--
--   * whole, by the Battlegrounds tab's Replay (BattleReplay.lua): Film.Full
--   * as one stop of a campaign's replay (ReplayHud.lua): Film.Cut, a few
--     seconds with its best moments, shorter for each match in a row
--
-- It shows only what the game lets an addon read in a match (Battle.lua's
-- timeline, m.tl): the bases changing hands and who took them, the score,
-- which base you stood at, your deaths, the honour lines. You're drawn at the
-- base's edge and along the road between two, never at a real position. A
-- battleground with no timeline gets its banners and its result.
--
-- Everything said at a moment uses only what came before it, and nothing on
-- the way (marks, camera) tells who will win.
local ADDON, ns = ...
local C, Battle = ns.C, ns.Battle
local Plan, D, H = ns.ReplayPlan, ns.ReplayDraw, ns.ReplayHud

local Film = { BAR = 44 }
ns.BattleFilm = Film

local W, MAPH, ART, BAR = D.W, 668, D.ART, Film.BAR
local C01, Rnd, Take, Done, Box, Pool = D.C01, D.Rnd, D.Take, D.Done, D.Box, D.Pool
local Clamp, Ease, Mix = Plan.Clamp, Plan.Ease, Plan.Mix
local floor, ceil, sin, cos, exp, abs = math.floor, math.ceil, math.sin, math.cos, math.exp, math.abs
local min, max, sqrt, atan2, pi = math.min, math.max, math.sqrt, math.atan2, math.pi

local DISC = C.TEX_STEP
local POI = "Interface\\Minimap\\POIIcons"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local FLAG = "Interface\\PVPFrame\\PVP-Banner-2"
local CREST = { Alliance = "Interface\\Timer\\Alliance-Logo", Horde = "Interface\\Timer\\Horde-Logo" }
local COL = { Alliance = { 0.23, 0.48, 0.88 }, Horde = { 0.82, 0.20, 0.17 }, none = { 0.52, 0.49, 0.41 } }
local INK = { Alliance = "#8cb8ff", Horde = "#ff7a6b" }
local CLOTH = { Alliance = { 0.18, 0.32, 0.75 }, Horde = { 0.69, 0.094, 0.078 } }
local GOLD, BONE, FIRE = "#ffd100", "#efe2c2", "#ffb21e"
local OTHER = { Alliance = "Horde", Horde = "Alliance" }
local SIDES = { "Alliance", "Horde" } -- left and right, as the game's score has them
local DOT = " \194\183 "

---------------------------------------------------------------------------
-- The field: where its bases stand and the roads its map draws, in the
-- map picture's own 1002 x 668
---------------------------------------------------------------------------

local ST, GM, BS, LM, FA = { 384, 186 }, { 591, 188 }, { 483, 296 }, { 386, 397 }, { 589, 390 }
local FIELD = {
    AB = {
        map = 1461,
        base = { ST = ST, GM = GM, BS = BS, LM = LM, FA = FA },
        home = { Alliance = { 322, 124 }, Horde = { 660, 460 } },
        rest = { 612, 384 }, -- a graveyard, when the match didn't say which
        road = {
            { { 322, 124 }, { 361, 154 } }, { { 361, 154 }, { 395, 163 }, { 431, 180 } },
            { { 431, 180 }, { 462, 190 }, { 489, 199 } },
            { { 431, 180 }, { 450, 167 }, { 485, 165 }, { 515, 172 }, { 545, 193 } },
            { { 545, 193 }, { 572, 226 }, { 586, 255 }, { 595, 310 } },
            { { 489, 199 }, { 513, 208 }, { 535, 238 }, { 560, 262 }, { 575, 293 }, { 595, 310 } },
            { { 595, 310 }, { 612, 332 }, { 616, 355 }, { 627, 395 } }, { { 627, 395 }, { 626, 427 } },
            { { 626, 427 }, { 660, 460 } }, { { 626, 427 }, { 593, 428 }, { 570, 416 } },
            { { 570, 416 }, { 526, 398 }, { 500, 374 } },
            { { 500, 374 }, { 470, 373 }, { 430, 345 }, { 395, 310 }, { 378, 294 } },
            { { 378, 294 }, { 379, 282 }, { 362, 245 }, { 361, 200 }, { 363, 176 } }, { { 363, 176 }, { 361, 154 } },
            { { 378, 294 }, { 360, 316 }, { 378, 360 }, { 400, 383 } },
            { { 400, 383 }, { 432, 411 }, { 478, 410 }, { 492, 397 }, { 500, 374 } },
            { { 489, 199 }, { 486, 235 }, { 483, 270 } }, { { 483, 270 }, BS }, { BS, { 487, 322 } },
            { { 487, 322 }, { 495, 352 }, { 500, 374 } }, { { 363, 176 }, ST }, { { 545, 193 }, GM },
            { { 627, 395 }, FA }, { { 570, 416 }, FA }, { { 400, 383 }, LM },
        },
    },
}
Film.FIELD = FIELD

local function Far(a, b) return sqrt((a[1] - b[1]) ^ 2 + (a[2] - b[2]) ^ 2) end
local function Key(p) return p[1] .. ":" .. p[2] end
local function Length(p)
    local l = 0
    for i = 2, #p do l = l + Far(p[i - 1], p[i]) end
    return l
end

-- the roads as a net: at each crossing, where each road leads and how long it is
local function Net(F)
    if F.net then return F.net end
    local net = {}
    local function Add(from, to, l, r)
        net[Key(from)] = net[Key(from)] or { p = from }
        table.insert(net[Key(from)], { to = Key(to), l = l, r = r })
    end
    for _, r in ipairs(F.road) do
        local l, back = Length(r), {}
        for i = #r, 1, -1 do back[#back + 1] = r[i] end
        Add(r[1], r[#r], l, r)
        Add(r[#r], r[1], l, back)
    end
    F.net, F.ways = net, {}
    return net
end

-- The shortest way by road from one crossing or base to another: its points.
-- A start off the roads (a graveyard) joins them at the nearest crossing.
local function Way(F, a, b)
    local net, lead = Net(F), nil
    if not net[Key(a)] then
        lead = a
        local best
        for _, n in pairs(net) do
            if not best or Far(n.p, lead) < Far(best, lead) then best = n.p end
        end
        a = best
    end
    local id = (lead and Key(lead) .. "/" or "") .. Key(a) .. ">" .. Key(b)
    if F.ways[id] then return F.ways[id] end
    local dist, from, done = { [Key(a)] = 0 }, {}, {}
    while true do
        local u
        for q, d in pairs(dist) do if not done[q] and (not u or d < dist[u]) then u = q end end
        if not u or u == Key(b) then break end
        done[u] = true
        for _, e in ipairs(net[u]) do
            local d = dist[u] + e.l
            if not dist[e.to] or d < dist[e.to] then dist[e.to], from[e.to] = d, { u, e.r } end
        end
    end
    local legs, c = {}, Key(b)
    while from[c] do
        table.insert(legs, 1, from[c][2])
        c = from[c][1]
    end
    local out = { lead }
    for _, r in ipairs(legs) do
        for _, p in ipairs(r) do
            local q = out[#out]
            if not (q and q[1] == p[1] and q[2] == p[2]) then out[#out + 1] = p end
        end
    end
    if #out < 2 then out = { lead or a, b } end
    F.ways[id] = out
    return out
end

-- The point f (0 to 1) along a way: x, y, the index of the point after it.
local function Along(p, f)
    local d = Length(p) * C01(f)
    for i = 2, #p do
        local l = Far(p[i - 1], p[i])
        if d <= l or i == #p then
            local q = l > 0 and C01(d / l) or 0
            return Mix(p[i - 1][1], p[i][1], q), Mix(p[i - 1][2], p[i][2], q), i
        end
        d = d - l
    end
end

---------------------------------------------------------------------------
-- The match, read once from what was recorded (pure data). Times are seconds
-- from the gates, or from coming in when you joined after them.
---------------------------------------------------------------------------

function Film.Clock(s)
    s = max(0, floor(s + 0.5))
    return ("%d:%02d"):format(floor(s / 60), s % 60)
end
function Film.Fmt(n)
    local s, k = tostring(floor(n + 0.5)), nil
    repeat s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2") until k == 0
    return s
end
local Clock, Fmt = Film.Clock, Film.Fmt
local function Count(n, one) return Fmt(n) .. " " .. one .. (n == 1 and "" or "s") end

-- your side, and who won (nil when you left early)
local function Sides(m)
    local side = m.side or UnitFactionGroup and UnitFactionGroup("player")
    side = side == "Alliance" and side or "Horde"
    return side, m.res == "won" and side or m.res == "lost" and OTHER[side] or nil
end

-- An honour line is a kill, but for the periodic bonus (80) and the end's
-- (240); a kill can come in the same line as the bonus (81 and up).
local function IsKill(n) return n > 0 and n < 160 and n ~= 80 end

-- m -> what happened, or nil and why.
function Film.Read(m)
    local tl = m and m.tl
    if type(tl) ~= "table" or #tl == 0 then return nil, "This match has no replay." end
    local F = FIELD[m.bg or ""]
    if not F then return nil, "Only Arathi Basin can be replayed so far." end
    local g0, gates = 0, false
    for _, e in ipairs(tl) do if e[2] == "g" then g0, gates = e[1], true break end end
    local side, winner = Sides(m)
    local P = { bg = m.bg, m = m, F = F, side = side, foe = OTHER[side], winner = winner, gates = gates,
        ev = {}, score = {}, you = {}, die = {}, hits = {}, near = {}, leads = {}, segs = {}, flags = {} }
    local last = 0
    for _, e in ipairs(tl) do
        local u, k = max(0, (e[1] or 0) - g0), e[2]
        if k == "a" or k == "d" or k == "t" then
            if F.base[e[3] or ""] and OTHER[e[4] or ""] then
                P.ev[#P.ev + 1] = { u = u, k = k, b = e[3], s = e[4], me = e[5] == 1, who = type(e[6]) == "string" and e[6] or nil }
            end
        elseif k == "s" then P.score[#P.score + 1] = { u = u, e[3] or 0, e[4] or 0 }
        elseif k == "z" then P.you[#P.you + 1] = { u = u, at = e[3] or "-" }
        elseif k == "x" then P.die[#P.die + 1] = { u = u, b = e[3], x = e[4], y = e[5] }
        elseif k == "v" then P.you[#P.you + 1] = { u = u, at = "alive" }
        elseif k == "h" then if OTHER[e[3] or ""] then P.near[#P.near + 1] = { u = u, s = e[3] } end
        elseif k == "k" then if IsKill(tonumber(e[3]) or 0) then P.hits[#P.hits + 1] = { u = u } end
        elseif k == "e" then P.over = P.over or u end
        last = max(last, u)
    end
    P.len = max(30, P.over or last)
    -- the final score, when the scoreboard's is known (m.score: yours, theirs)
    if m.score and m.score[1] and m.score[2] then P.score[#P.score + 1] = { u = P.len, m.score[1], m.score[2] } end
    table.sort(P.score, function(a, b) return a.u < b.u end)
    -- each flag: how many that player has touched, how close a save was, how
    -- many bases its side holds then, how often the base has turned
    local own, turns, struck, touched, mine = {}, {}, {}, {}, {}
    for i, e in ipairs(P.ev) do
        local was = P.ev[i - 1]
        -- a saved base is said to be taken too, in the same breath
        if not (e.k == "t" and was and was.k == "d" and was.b == e.b and e.u - was.u <= 1) then
            local who = e.k ~= "t" and (e.who or e.me and "me")
            if who then
                touched[who] = (touched[who] or 0) + 1
                e.nth = touched[who]
            end
            if e.k == "a" then
                struck[e.b], mine[e.b] = e.u, e.me
            else
                if e.k == "d" then
                    e.left = struck[e.b] and max(0, Battle.TURN - (e.u - struck[e.b]))
                else
                    if own[e.b] and own[e.b] ~= e.s then turns[e.b] = (turns[e.b] or 0) + 1 end
                    e.turn = turns[e.b] or 0
                    e.yours = mine[e.b] and e.s == side or nil -- the banner you raised held
                end
                own[e.b], mine[e.b] = e.s, nil
                e.held = 0
                for _, s in pairs(own) do if s == e.s then e.held = e.held + 1 end end
            end
            P.flags[#P.flags + 1] = e
            e.i = #P.flags
        end
    end
    -- the lead changing hands (from the score reads)
    local lead
    for _, s in ipairs(P.score) do
        local l = s[1] > s[2] and side or s[2] > s[1] and P.foe or lead
        if l and lead and l ~= lead then P.leads[#P.leads + 1] = { u = s.u, s = l, n = #P.leads + 1 } end
        lead = l
    end
    for _, d in ipairs(P.die) do
        d.up = d.u + 25
        for _, y in ipairs(P.you) do if y.at == "alive" and y.u > d.u then d.up = y.u break end end
    end
    -- where you stood: the subzone is real, the way between two is the road's
    local stops, segs = {}, P.segs
    for _, y in ipairs(P.you) do
        local down = false
        for _, d in ipairs(P.die) do down = down or y.u > d.u and y.u < d.up end
        if F.base[y.at] and not down or y.at == "alive" then stops[#stops + 1] = y end
    end
    local at, p, b = 0, F.home[side], "home"
    local function Fell(from, to)
        for _, d in ipairs(P.die) do if d.u >= from and d.u <= to then return d end end
    end
    for _, y in ipairs(stops) do
        if y.at == "alive" then
            local d = Fell(at, y.u)
            segs[#segs + 1] = { a = at, z = d and d.u or y.u, p = p, b = b }
            if d then segs[#segs + 1] = { a = d.u, z = y.u, p = p, b = b, dead = true } end
            p, b = d and d.x and d.y and { d.x * W, d.y * MAPH } or F.rest, "rest"
        elseif b == y.at then
            segs[#segs + 1] = { a = at, z = y.u, p = p, b = b }
        else
            local left
            for _, o in ipairs(P.you) do if o.u > at and o.u <= y.u and o.at == "-" then left = o.u break end end
            local l = b == "home" and min(2, y.u) or b == "rest" and at or left or max(at, y.u - 14)
            if l > at then segs[#segs + 1] = { a = at, z = l, p = p, b = b } end
            segs[#segs + 1] = { a = l, z = y.u, way = Way(F, p, F.base[y.at]), b = y.at }
            p, b = F.base[y.at], y.at
        end
        at = y.u
    end
    local d = Fell(at, P.len + 1)
    if d then
        segs[#segs + 1] = { a = at, z = d.u, p = p, b = b }
        segs[#segs + 1] = { a = d.u, z = d.up, p = p, b = b, dead = true }
        at = d.up
    end
    segs[#segs + 1] = { a = at, z = P.len + 99, p = p, b = b }
    -- your kills: which of this life it is, and how many in 20 seconds
    local life, fell = 0, 1
    for i, h in ipairs(P.hits) do
        while P.die[fell] and P.die[fell].u <= h.u do life, fell = 0, fell + 1 end
        life = life + 1
        h.i, h.life, h.fast = i, life, 0
        for j = i, 1, -1 do
            if h.u - P.hits[j].u > 20 then break end
            h.fast = h.fast + 1
        end
        h.b = Film.You(P, h.u).b
    end
    return P
end

-- Every base at u: owner, contesting side and since when.
function Film.Bases(P, u)
    local s = {}
    for k in pairs(P.F.base) do s[k] = {} end
    for _, e in ipairs(P.ev) do
        if e.u > u + 1e-3 then break end
        local b = s[e.b]
        if e.k == "a" then b.cont, b.ct = e.s, e.u else b.own, b.cont, b.ct = e.s, nil, nil end
    end
    return s
end

-- The score at u: yours, theirs, eased between the reads.
function Film.Score(P, u)
    local prev = { u = 0, 0, 0 }
    for _, s in ipairs(P.score) do
        if s.u >= u then
            local f = s.u > prev.u and C01((u - prev.u) / (s.u - prev.u)) or 1
            return Mix(prev[1], s[1], f), Mix(prev[2], s[2], f)
        end
        prev = s
    end
    return prev[1], prev[2]
end
-- the same, the Alliance's first
local function Points(P, u)
    local a, b = Film.Score(P, u)
    if P.side == "Alliance" then return a, b end
    return b, a
end

-- Where you are at u: { x, y, b (the base), r (heading), dead, go }.
function Film.You(P, u)
    local s = P.segs[1]
    for _, q in ipairs(P.segs) do
        if q.a > u then break end
        s = q
    end
    if s.way then
        local f = (u - s.a) / max(1, s.z - s.a)
        local x, y = Along(s.way, f)
        local nx, ny = Along(s.way, min(1, f + 0.02))
        return { x = x, y = y, b = s.b, go = true, r = (nx ~= x or ny ~= y) and atan2(ny - y, nx - x) or 0 }
    end
    -- at a base you stand at its edge and shift about a little
    local w = P.F.base[s.b] and 1 or 0
    local k = s.dead and s.a or u
    return { x = s.p[1] + w * (sin(k * 0.071) * 11 + sin(k * 0.19 + 1) * 5 + 46),
        y = s.p[2] + w * (sin(k * 0.093 + 2) * 8 + sin(k * 0.23) * 3 + 12),
        b = s.b, dead = s.dead, r = w * sin(k * 0.12) * 0.9 - pi / 2 }
end

---------------------------------------------------------------------------
-- Film time and match time: slow on the moments, quick over the quiet
---------------------------------------------------------------------------

-- moments { u, h (seconds held) }, gap(d): the seconds d quiet ones take, v0
-- before the field, tail after the end.
local function Warp(P, moms, gap, v0, tail)
    for _, m in ipairs(moms) do m.u = min(m.u, P.len) end
    table.sort(moms, function(a, b) return a.u < b.u end)
    local V, v, u = { { 0, 0 }, { v0, 0 } }, v0, 0
    for _, m in ipairs(moms) do
        if m.u > u then
            v = v + gap(m.u - u)
            u = m.u
            V[#V + 1] = { v, u }
        end
        m.v = v
        v = v + m.h
        V[#V + 1] = { v, u }
    end
    if P.len > u then
        v = v + gap(P.len - u)
        V[#V + 1] = { v, P.len }
    end
    V[#V + 1] = { v + tail, P.len }
    return { P = P, V = V, moms = moms, over = v, L = v + tail, path = {} }
end
local function Between(V, x, from, to)
    local i = 2
    while i < #V and V[i][from] < x do i = i + 1 end
    local a, b = V[i - 1], V[i]
    return Mix(a[to], b[to], C01((x - a[from]) / max(1e-6, b[from] - a[from])))
end
-- match time at film time v, and film time at match time u
function Film.Time(f, v) return Between(f.V, v, 1, 2) end
function Film.When(f, u)
    for _, m in ipairs(f.moms) do if abs(m.u - u) < 0.01 then return m.v end end
    return Between(f.V, u, 2, 1)
end

-- when each thing comes, in film time
local function Stamp(f)
    local at = {}
    for _, m in ipairs(f.moms) do if m.of then at[m.of] = m.v end end
    for _, list in ipairs({ f.P.flags, f.P.hits, f.P.die, f.P.leads }) do
        for _, x in ipairs(list) do at[x] = at[x] or Film.When(f, x.u) end
    end
    f.at = at
    return f
end

-- The camera: where each moment wants it, smoothed over sig seconds both ways.
local REST, STEP = { 494, 300, 1.14 }, 20
local function Camera(f, want, sig)
    local n, raw = ceil(f.L * STEP) + 2, {}
    for i = 1, n do raw[i] = want((i - 1) / STEP) end
    local r, w, sum = ceil(sig * 3 * STEP), {}, 0
    for j = -r, r do
        w[j] = exp(-(j / STEP / sig) ^ 2 / 2)
        sum = sum + w[j]
    end
    f.cam = {}
    for i = 1, n do
        local x, y, z = 0, 0, 0
        for j = -r, r do
            local q, g = raw[Clamp(i + j, 1, n)], w[j]
            x, y, z = x + q[1] * g, y + q[2] * g, z + q[3] * g
        end
        f.cam[i] = { x / sum, y / sum, z / sum }
    end
end
local function Look(f, v)
    local q = Clamp(v * STEP + 1, 1, #f.cam - 0.001)
    local i = floor(q)
    local a, b = f.cam[i], f.cam[i + 1]
    q = q - i
    return Mix(a[1], b[1], q), Mix(a[2], b[2], q), Mix(a[3], b[3], q)
end
-- It leans towards what's happening and never chases it: the five bases stay
-- in the picture, at one zoom. Joe, 2026-12-22, over a camera that went from
-- flag to flag: "The camera sway is a bit much."
local LEAN, NEAR = 0.3, 1.24
local function Lean(p) return { Mix(REST[1], p[1], LEAN), Mix(REST[2], p[2], LEAN), NEAR } end

---------------------------------------------------------------------------
-- What's said at a flag
---------------------------------------------------------------------------

local function Ord(n)
    local t = n % 100
    return n .. ((t > 10 and t < 14) and "TH" or ({ "ST", "ND", "RD" })[n % 10] or "TH")
end
-- a player's name, without a realm
local function Name(n) return (tostring(n):gsub("%-.*$", "")) end
local function BaseName(P, key)
    local p = Battle.PlaceBy(P.bg, "key", key)
    return p and p.name or key
end

-- Whose it was: the player's name when it was recorded.
function Film.Who(e)
    if e.k == "t" then return ("THE %s HOLDS IT"):format(e.s:upper()) end
    if e.who then return Name(e.who):upper() end
    if e.me then return "YOU" end
    return ("THE %s %s"):format(e.s:upper(), e.k == "a" and "ASSAULTS" or "DEFENDS")
end

-- What made it special, and whether it's a big one; or nil.
function Film.Shout(e)
    if e.k == "d" and e.left then
        local n = max(1, floor(e.left + 0.5))
        if e.left <= 10 then return ("SAVED WITH %d SECOND%s LEFT"):format(n, n == 1 and "" or "S"), true end
        return ("SAVED, %d SECONDS TO SPARE"):format(n)
    elseif e.k == "t" then
        if e.held == 5 then return "ALL FIVE BASES", true end
        if e.held == 4 then return "FOUR BASES", true end
        if e.turn > 1 then return ("TURNED FOR THE %s TIME"):format(Ord(e.turn)) end
        if e.yours then return "YOUR BANNER HELD" end
    elseif e.k == "a" then
        if e.i == 1 then return "FIRST TO A FLAG" end
        if e.nth == 2 then return "AGAIN" end
        if (e.nth or 0) > 2 then return ("FLAG NUMBER %d"):format(e.nth) end
    end
end

---------------------------------------------------------------------------
-- The two films
---------------------------------------------------------------------------

-- The whole match (the Battlegrounds tab), in seconds at 1x. mine: it stops
-- only for what you did.
local FULL = { open = 2.95, part = 0.95, v0 = 4.1, tail = 7.25, soft = 2.2,
    a = 0.42, t = 0.62, big = 1.25, lead = 0.55, die = 1.0, near = 0.7 }
function Film.Full(m, mine)
    local P, why = Film.Read(m)
    if not P then return nil, why end
    local moms = {}
    for _, e in ipairs(P.flags) do
        if not mine or e.me or e.yours then
            local big = e.k == "d" and e.left and e.left <= 10 or e.k == "t" and e.held >= 4
            moms[#moms + 1] = { u = e.u, h = e.k == "a" and FULL.a or big and FULL.big or FULL.t, big = big, of = e, e = e, tick = COL[e.s] }
        end
    end
    for _, d in ipairs(P.die) do moms[#moms + 1] = { u = d.u, h = FULL.die, of = d, d = d, tick = { 1, 1, 1 } } end
    if not mine then
        for _, l in ipairs(P.leads) do moms[#moms + 1] = { u = l.u, h = FULL.lead, of = l, l = l, tick = { 1, 0.82, 0 } } end
        for _, n in ipairs(P.near) do moms[#moms + 1] = { u = n.u, h = FULL.near, near = n.s, tick = COL[n.s] } end
    end
    local f = Stamp(Warp(P, moms, function(g) return 0.12 + min(2.2, 0.07 * g ^ 0.75) end, FULL.v0, FULL.tail))
    f.full, f.name = true, Battle.BY[P.bg].name
    -- what there is to read goes no faster than at 1x, a flag that's no big
    -- moment a little (BattleReplay.lua; Plan.Held). The end stays up by itself.
    local holds = { { 0.9, FULL.open - 0.1, 1 } }
    for _, m in ipairs(moms) do
        holds[#holds + 1] = { m.v, m.v + (m.big and 1.2 or m.e and 0.7 or 0.9), 1, m.e and not m.big }
    end
    holds[#holds + 1] = { f.over, f.over + 1.5, 1 }
    f.holds = holds
    Camera(f, function(v)
        if v < 3 or v > f.over + 0.4 then return REST end
        for _, q in ipairs(moms) do
            if v < q.v + q.h * 0.9 then
                local p = q.e and P.F.base[q.e.b]
                if not p and q.d then
                    local y = Film.You(P, q.u)
                    p = { y.x, y.y }
                end
                if p then return Lean(p) end -- (a lead change is nowhere: on to what's next)
            end
        end
        return REST
    end, FULL.soft)
    return f
end

-- One stop of a campaign's replay. Joe picked the middle of three lengths,
-- with a "further speed up tier beyond 2 in a row" (2026-12-22). In seconds at
-- 1x: a match on its own 10.6 with its two best moments, one straight after it
-- 7.6 with one, and from the third on 4.6 with none.
local CUTS = {
    { grow = 0.45, hold = 1.15, part = 0.5, lapse = 3.0, n = 2, read = 2.7 },
    { grow = 0.45, hold = 0.69, part = 0.5, lapse = 1.95, n = 1, read = 2.295, again = true },
    { grow = 0.3, hold = 0.55, part = 0.35, lapse = 1.25, n = 0, read = 1.4, again = true, quick = 1.9 },
}
local CLOSE, OUT, STOP, RESULT = 0.45, 0.42, 1.05, 2.4

-- What's worth stopping for in a match: the best n, in the order they came.
function Film.Best(P, n)
    local c = {}
    local function Add(u, s, w, text, b, of, who, me)
        c[#c + 1] = { u = u, s = s, w = w, text = text, b = b, h = STOP, of = of, who = who, me = me }
    end
    for _, e in ipairs(P.flags) do
        local the = "THE " .. e.s:upper()
        if e.k == "d" and e.left then
            Add(e.u, e.s, e.left <= 10 and 100 - e.left or e.left <= 25 and 50 or 20, (Film.Shout(e)), e.b, e,
                e.who and Name(e.who):upper() or e.me and "YOU" or nil)
        elseif e.k == "t" then
            if e.held == 5 then Add(e.u, e.s, 95, the .. " HOLDS ALL FIVE", e.b, e)
            elseif e.held == 4 then Add(e.u, e.s, 62, the .. " HOLDS FOUR BASES", e.b, e)
            elseif e.turn > 1 then Add(e.u, e.s, 36 + e.turn, BaseName(P, e.b):upper() .. " TURNS AGAIN", e.b, e) end
        end
    end
    local l = P.leads[#P.leads]
    if l and l.u > P.len * 0.2 then Add(l.u, l.s, 58, ("THE %s TAKES THE LEAD"):format(l.s:upper()), nil, l) end
    local best
    for _, h in ipairs(P.hits) do if not best or h.fast > best.fast then best = h end end
    if best and best.fast >= 4 and P.F.base[best.b] then
        Add(best.u, P.side, 46 + 2 * best.fast, ("%d KILLS IN 20 SECONDS"):format(best.fast), best.b, best, nil, true)
    end
    table.sort(c, function(a, b) if a.w ~= b.w then return a.w > b.w end return a.u < b.u end)
    local got, seen = {}, {}
    for _, q in ipairs(c) do
        if #got >= n then break end
        local skip = seen[q.text]
        for _, o in ipairs(got) do skip = skip or abs(o.u - q.u) < 20 end
        if not skip then
            seen[q.text] = true
            got[#got + 1] = q
        end
    end
    return got
end

-- nth: 1 for a match on its own, 2 for one straight after it, and so on.
function Film.Cut(m, nth)
    nth = nth or 1
    local cut = CUTS[min(nth, #CUTS)]
    local P, f = Film.Read(m), nil
    if P then
        f = Stamp(Warp(P, Film.Best(P, cut.n), function(g) return g * cut.lapse / P.len end,
            cut.grow + cut.hold + cut.part * 0.7, CLOSE + cut.read + OUT))
        f.close = CLOSE
        Camera(f, function(v)
            if v > f.over then return REST end
            for _, q in ipairs(f.moms) do
                if q.b and v < q.v + q.h then return Lean(P.F.base[q.b]) end
            end
            return REST
        end, 0.6)
    else
        -- nothing of the match itself was kept: its banners and its result
        local side, winner = Sides(m)
        P = { bg = m.bg, m = m, side = side, winner = winner, len = m.len or 0, flags = {}, hits = {}, die = {}, leads = {},
            score = { { u = 0, m.score and m.score[1] or 0, m.score and m.score[2] or 0 } } }
        local over, tail = cut.grow + cut.hold, cut.read + OUT
        f = { P = P, flat = true, close = 0, over = over, L = over + tail, moms = {}, at = {} }
    end
    f.cut, f.nth = cut, nth
    -- where the result stands whole, to be read (ReplayRead.lua); the third in
    -- a row goes by as quickly as it was made to
    -- (nor does its name or a moment of it: { from, to, real seconds })
    if nth < 3 then
        f.told = { { cut.grow * 0.7 + 0.1, cut.grow + cut.hold - 0.1, nth == 1 and 1.15 or 0.7 } }
        for _, q in ipairs(f.moms) do f.told[#f.told + 1] = { q.v, q.v + q.h, q.h } end
        f.told[#f.told + 1] = { f.over + f.close + 1 / (cut.quick or 1), f.L - OUT - 0.05, RESULT }
    end
    f.name = Battle.BY[m.bg or ""] and Battle.BY[m.bg].name or "A battleground"
    return f
end

-- How much of the map the banners hide at v (0 to 1): the running count in
-- the corner steps back while they do.
function Film.Covered(f, v)
    local fin, cut = v - f.over, f.cut
    local up = Ease((v - cut.grow * 0.6) / (cut.grow * 0.4))
    if fin > 0 then return (f.flat and 1 or Ease(fin / 0.3)) * (1 - Ease((fin - f.close - 0.35) / 0.35)) end
    return f.flat and up or up * (1 - Ease((v - cut.grow - cut.hold) / cut.part))
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local function Canvas(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(lv)
    local c = { f = f, all = {} }
    local function Add(name, kind, layer, sub, blend)
        c[name] = Pool(f, kind, layer, sub, blend)
        c.all[#c.all + 1] = c[name]
    end
    Add("ground", "tex", "BACKGROUND", -8)
    for i = 1, 2 do -- the two great banners: the second lies over the first
        Add("cloth" .. i, "tex", "BACKGROUND", i * 4 - 7)
        Add("hem" .. i, "tex", "BACKGROUND", i * 4 - 6)
        Add("shade" .. i, "tex", "BACKGROUND", i * 4 - 5)
        Add("crest" .. i, "tex", "BACKGROUND", i * 4 - 4)
    end
    Add("rod", "tex", "BACKGROUND", 5)
    Add("band", "tex", "BACKGROUND", 7)
    Add("case", "line", "BORDER", -8)
    Add("ink", "line", "BORDER", -7)
    Add("plate", "tex", "BORDER", -6)
    Add("bar", "tex", "BORDER", -5)
    Add("fill", "tex", "BORDER", -4)
    Add("dark", "tex", "BORDER", 0)
    Add("gilt", "tex", "BORDER", 1)
    Add("disc", "tex", "BORDER", 2)
    Add("icon", "tex", "BORDER", 3)
    Add("bead", "tex", "BORDER", 4)
    Add("lit", "tex", "BORDER", 5)
    Add("pole", "tex", "ARTWORK", 0)
    Add("wood", "tex", "ARTWORK", 1)
    Add("flag", "tex", "ARTWORK", 2)
    Add("sign", "tex", "ARTWORK", 3)
    Add("skull", "tex", "ARTWORK", 4)
    Add("me", "tex", "ARTWORK", 5)
    Add("glow", "tex", "OVERLAY", 0, "ADD")
    Add("top", "tex", "OVERLAY", 1, "ADD")
    c.wf = CreateFrame("Frame", nil, f)
    c.wf:SetAllPoints(f)
    c.wf:SetFrameLevel(lv + 1)
    c.words = Pool(c.wf, "word")
    c.words.make = H.NewWord
    c.all[#c.all + 1] = c.words
    return c
end

-- stage: 1002 wide; L: the level its first frame takes (it uses twelve).
function Film.Build(stage, L)
    local V = { stage = stage }
    V.root = CreateFrame("Frame", nil, stage)
    V.root:SetAllPoints(stage)
    V.root:SetFrameLevel(L)
    V.film = CreateFrame("Frame", nil, V.root)
    V.film:SetFrameLevel(L + 1)
    V.box = CreateFrame("Frame", nil, V.film)
    V.box:SetAllPoints(V.film)
    V.box:SetFrameLevel(L + 1)
    if V.box.SetClipsChildren then V.box:SetClipsChildren(true) end
    V.sheet = CreateFrame("Frame", nil, V.box)
    V.sheet:SetSize(W, MAPH)
    V.sheet:SetFrameLevel(L + 2)
    V.tiles = {}
    for i = 1, 12 do V.tiles[i] = D.Tile(V.sheet, nil, (i - 1) % 4, floor((i - 1) / 4), 256, 256, W, MAPH) end
    -- (a canvas takes three levels: its art, its words, each word's own frame)
    V.field, V.board, V.cur = Canvas(V.box, L + 3), Canvas(V.film, L + 6), Canvas(V.film, L + 9)
    -- words are measured by the campaign replay's own (H.Width), which may
    -- not have been opened yet
    if not H.V.measure then
        H.V.measure = V.root:CreateFontString(nil, "OVERLAY")
        H.V.measure:SetFont("Fonts\\FRIZQT__.TTF", 14, "THICKOUTLINE")
        H.V.measure:SetAlpha(0)
    end
    V.root:Hide()
    return V
end

local function Clean(V)
    for _, c in ipairs({ V.field, V.board, V.cur }) do
        for _, p in ipairs(c.all) do Done(p) end
    end
end
function Film.Hide(V)
    if not (V and V.root:IsShown()) then return end
    Clean(V)
    V.root:Hide()
end

local function LayMap(V, map)
    if V.map == map then return end
    V.map = map
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    for i, t in ipairs(V.tiles) do t:SetTexture(files and files[i] or nil, nil, nil, "TRILINEAR") end
end

---------------------------------------------------------------------------
-- Drawing kit (stage units, y down)
---------------------------------------------------------------------------

local WHITE = { 1, 1, 1 }
local function Out(v) return 1 - (1 - C01(v)) ^ 3 end
-- words land big and snap to size, as the game's crits do
local function Crit(a, fx) return fx and 1 + 1.1 * exp(-max(0, a) * 12) or 1 end
-- up while a < d, then gone within f
local function Up(a, d, f) return a < 0 and 0 or 1 - Ease((a - d) / (f or 0.25)) end

local function Put(pool, file, x, y, w, h, col, a, rot)
    if a <= 0.004 then return end
    local t = Take(pool)
    t:SetTexture(file)
    t:SetTexCoord(0, 1, 0, 1)
    t:SetVertexColor(col[1], col[2], col[3], C01(a))
    t:SetRotation(rot or 0)
    Box(t, pool.f, x, y, w, h)
    return t
end
local function Grey(t, on)
    if t.SetDesaturation then t:SetDesaturation(on) else t:SetDesaturated(on > 0.5) end
end
-- a plain rectangle, from its top left
local function Rect(pool, x, y, w, h, col, a)
    if w < 0.3 then return end
    local t = Take(pool)
    t:SetColorTexture(col[1], col[2], col[3], C01(a))
    t:SetVertexColor(1, 1, 1, 1)
    Box(t, pool.f, x + w / 2, y + h / 2, w, h)
end

-- Words with their middle at y. fit: the widest they may be.
local function Say(c, text, x, y, size, color, a, k, fit)
    k = k or 1
    if fit then k = min(k, fit / max(1, H.Width(text, size))) end
    local on, pool = H.V.on, H.V.pool
    H.V.on, H.V.pool = c.wf, c.words
    H.Say(text, x, y + size * 0.34, size, color, a, k, "c", nil, size >= 18 and "THICKOUTLINE" or "OUTLINE")
    H.V.on, H.V.pool = on, pool
end
-- the same over the field: kept whole on the picture, clear of the score
local function Call(c, text, x, y, size, color, a, k)
    if a <= 0.004 then return end
    k = min(k, (W - 20) / max(1, H.Width(text, size)))
    local half = H.Width(text, size) * k / 2 + 10
    Say(c, text, Clamp(x, half, W - half), max(y, 74), size, color, a, k)
end

local function Ring(c, x, y, r, col, a) Put(c.glow, ART .. "ring", x, y, r * 2, r * 2, col, a) end
local function Glow(c, x, y, r, col, a) Put(c.glow, C.TEX_DOT, x, y, r * 2, r * 2, col, a) end
local STEEL = { 1, 0.94, 0.8 }
local function Slash(c, x, y, l, rot, a)
    if a < 0 or a > 0.34 then return end
    local s, f = Out(a / 0.09), 1 - Ease((a - 0.1) / 0.24)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.085 * (1 + f * 0.4), STEEL, f, -rot)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.05, WHITE, f, -rot)
end
local function Sparks(c, x, y, a, col, n, r, seed, life)
    life = life or 0.7
    if a < 0 or a > life then return end
    local t = Out(a / life)
    for i = 0, n - 1 do
        local w = Rnd(seed * 7 + i) * 2 * pi
        local d = r * (0.45 + Rnd(seed + i * 3) * 0.55) * t
        Glow(c, x + cos(w) * d, y + sin(w) * d + a * a * 26, 3.6 * (1 - t) + 1.4, col, 1 - t)
    end
end

-- A base's seal: the game's own symbol for it in the state it's in, and the
-- 30 beads that fill over the minute it's contested.
local STATE = { Alliance = { a = 1, h = 2 }, Horde = { a = 3, h = 4 } }
local UMBER, GILT, NIGHT, BEADS = { 0.08, 0.047, 0.02 }, { 0.9, 0.74, 0.38 }, { 0.1, 0.063, 0.027 }, 30
local function Seal(c, bg, key, b, x, y, r, u, a)
    local col = COL[b.own or "none"]
    Put(c.dark, DISC, x, y, r * 2.4, r * 2.4, UMBER, 0.85 * a)
    Put(c.gilt, DISC, x, y, r * 2.26, r * 2.26, GILT, a)
    Put(c.disc, DISC, x, y, r * 2, r * 2, { col[1] * 0.75, col[2] * 0.75, col[3] * 0.75 }, a)
    local poi = Battle.POI[bg] and Battle.POI[bg][key]
    local t = poi and Put(c.icon, POI, x, y, r * 1.38, r * 1.38, WHITE, a)
    if t then t:SetTexCoord(ns.ChronBattle.POICoords(poi + (b.cont and STATE[b.cont].a or b.own and STATE[b.own].h or 0))) end
    if b.cont and u then
        local lit = C01((u - b.ct) / Battle.TURN) * BEADS
        for i = 0, BEADS - 1 do
            local w = (i + 0.5) / BEADS * 2 * pi - pi / 2
            local px, py = x + cos(w) * r * 1.5, y + sin(w) * r * 1.5
            Put(c.bead, DISC, px, py, r * 0.34, r * 0.34, NIGHT, a)
            if i < lit then Put(c.lit, DISC, px, py, r * 0.25, r * 0.25, COL[b.cont], a) end
        end
    end
end

-- A small banner planted beside a base, falling into place.
local POLE, WOOD = { 0.1, 0.06, 0.024 }, { 0.79, 0.63, 0.29 }
local function Plant(c, side, x, y, h, a)
    if a < 0 then return end
    local al, w = C01(a * 14), h * 0.55
    y = y - (1 - Out(a / 0.13)) * 90
    Rect(c.pole, x - 1.8, y - h, 3.6, h, POLE, al)
    Rect(c.wood, x - 0.9, y - h, 1.8, h, WOOD, al)
    local t = Put(c.flag, FLAG, x + w / 2, y - h * 1.02 + w * 0.892, w, w * 1.784, CLOTH[side], al)
    if t then t:SetTexCoord(0, 125 / 128, 0, 223 / 256) end
    Put(c.sign, CREST[side], x + w / 2, y - h * 1.02 + w * 0.589, w * 0.58, w * 0.58, WHITE, al)
end

-- A great banner hung by its middle from (x, top), w wide, turned by sway.
-- i: 1 or 2, which lies over; grey: its colour gone.
local ASH, SOOT, BLACK = { 0.19, 0.19, 0.19 }, { 0.6, 0.6, 0.6 }, { 0, 0, 0 }
local function Great(c, side, i, x, top, w, sway, grey)
    local h, s, at = w * 900 / 560, w * 330 / 560, w * 223 / 560
    local function Hang(pool, file, down, ww, hh, col, a, drop)
        local t = Put(pool, file, x - sin(sway) * down, top + cos(sway) * down + (drop or 0), ww, hh, col, a, -sway)
        Grey(t, grey and 1 or 0)
    end
    Hang(c["cloth" .. i], ART .. "banner-cloth", h / 2, w, h, grey and ASH or CLOTH[side], 1)
    Hang(c["hem" .. i], ART .. "banner-hem", h / 2, w, h, grey and SOOT or WHITE, 1)
    Hang(c["shade" .. i], CREST[side], at, s * 1.03, s * 1.03, BLACK, 0.45, 5)
    Hang(c["crest" .. i], CREST[side], at, s, s, grey and SOOT or WHITE, 1)
end
local BRONZE, SHINE = { 0.54, 0.4, 0.16 }, { 0.89, 0.73, 0.38 }
local function Rod(c, x, y, w)
    Rect(c.rod, x - w / 2, y - 7, w, 13, POLE, 1)
    Rect(c.plate, x - w / 2 + 2, y - 5, w - 4, 8, BRONZE, 1)
    Rect(c.bar, x - w / 2 + 2, y - 5, w - 4, 2, SHINE, 1)
end
-- Both banners, from closed (0) to off the picture (1). lift(i): how far
-- above its place each still hangs.
local function Curtain(c, v, open, lift)
    for i, side in ipairs(SIDES) do
        local d = i * 2 - 3
        local x = W / 2 + d * (246 + open * 560)
        Great(c, side, i, x, -6 - (lift and lift(i) or 0), 508, -d * 0.05 * sin(open * pi) + sin(v * 1.3 + d) * 0.004)
        Rod(c, x, 6, 508)
    end
end

local TAR = { 0.063, 0.039, 0.024 }
local function Band(c, y, w, h, a) Put(c.band, ART .. "band", W / 2, y, w, h, TAR, a) end

-- The score, over the middle of the field: the Alliance on the left, as the
-- game has it. A side that just took the lead swells.
local TROUGH = { 0.165, 0.125, 0.082 }
local function Board(c, f, u, v, a, fx)
    if a <= 0.004 then return end
    c.f:SetAlpha(a)
    Rect(c.plate, W / 2 - 250, 8, 500, 48, TAR, 0.86)
    Rect(c.bar, W / 2 - 250, 55, 500, 2, BRONZE, 1)
    local score = { Points(f.P, u) }
    for i, side in ipairs(SIDES) do
        local d, n = i * 2 - 3, score[i]
        local w = 146 * C01(n / 2000)
        Put(c.sign, CREST[side], W / 2 + d * 222, 31, 46, 46, WHITE, 1)
        Rect(c.bar, i == 1 and W / 2 - 192 or W / 2 + 46, 42, 146, 6, TROUGH, 1)
        Rect(c.fill, i == 1 and W / 2 - 46 - w or W / 2 + 46, 42, w, 6, COL[side], 1)
        local since = 9
        for _, l in ipairs(f.P.leads) do if l.s == side and f.at[l] <= v then since = v - f.at[l] end end
        Say(c, Fmt(n), W / 2 + d * 119, 26, 25, INK[side], 1, since < 1 and Crit(since, fx) or 1)
    end
    Say(c, Clock(u), W / 2, 31, 19, BONE, 1)
end

---------------------------------------------------------------------------
-- The field at v
---------------------------------------------------------------------------

-- Whoever ran for a flag comes in along the road, from the nearest base their
-- side held. The way is drawn; the name and the second are real.
local function RunPath(f, e)
    if f.path[e] then return f.path[e] end
    local F = f.P.F
    local from, best = F.home[e.s], nil
    for k, b in pairs(Film.Bases(f.P, e.u - 1)) do
        if b.own == e.s and k ~= e.b then
            local l = Length(Way(F, F.base[k], F.base[e.b]))
            if not best or l < best then best, from = l, F.base[k] end
        end
    end
    f.path[e] = Way(F, from, F.base[e.b])
    return f.path[e]
end
local function Run(c, f, e, a, X, Y, z)
    local w, q, al = RunPath(f, e), Ease(a / 0.42), 1 - Ease((a - 0.42) / 0.4)
    local x1, y1, i1 = Along(w, max(0, q - 0.45))
    local x2, y2, i2 = Along(w, q)
    local wide, col = 4.5 * z ^ 0.3, COL[e.s]
    for i = i1, i2 do
        local bx, by = i == i2 and x2 or w[i][1], i == i2 and y2 or w[i][2]
        for j = 1, 2 do
            local l = Take(j == 1 and c.case or c.ink)
            l:SetStartPoint("TOPLEFT", c.f, X + x1 * z, -(Y + y1 * z))
            l:SetEndPoint("TOPLEFT", c.f, X + bx * z, -(Y + by * z))
            l:SetThickness(j == 1 and wide * 1.6 or wide)
            if j == 1 then l:SetColorTexture(0.1, 0.043, 0.02, al) else l:SetColorTexture(col[1], col[2], col[3], al) end
        end
        x1, y1 = bx, by
    end
    Glow(c, X + x2 * z, Y + y2 * z, 15 * z ^ 0.5, col, 0.9 * al)
end

local EMBER = { Alliance = { 0.51, 0.7, 1 }, Horde = { 1, 0.47, 0.27 } }
local BRASS, BLOOD = { 1, 0.88, 0.59 }, { 1, 0.35, 0.23 }

-- o: { r (a seal's radius), wave (a hit ring's reach), hot (a kill's slash),
-- runs }. Returns where the map's corner is, the zoom, and you on the stage.
local function Field(V, f, v, u, VH, grey, shake, fx, o)
    local c, P = V.field, f.P
    local F = P.F
    LayMap(V, F.map)
    local cx, cy, z = Look(f, v)
    z = max(z, VH / MAPH)
    cx = Clamp(cx + sin(v * 90) * shake / z, W / 2 / z, W - W / 2 / z)
    cy = Clamp(cy + cos(v * 77) * shake / z, VH / 2 / z, MAPH - VH / 2 / z)
    local X, Y = W / 2 - cx * z, VH / 2 - cy * z
    V.sheet:SetScale(z)
    V.sheet:ClearAllPoints()
    V.sheet:SetPoint("TOPLEFT", V.box, "TOPLEFT", X / z, -Y / z)
    if V.grey ~= grey then
        V.grey = grey
        for _, t in ipairs(V.tiles) do
            Grey(t, grey)
            t:SetVertexColor(1 - 0.25 * grey, 1 - 0.25 * grey, 1 - 0.25 * grey, 1)
        end
    end
    if o.runs then
        for _, e in ipairs(P.flags) do
            local a = v - f.at[e] + 0.42
            if e.k == "a" and a >= 0 and a <= 0.82 then Run(c, f, e, a, X, Y, z) end
        end
    end
    local bases = Film.Bases(P, u)
    for key, p in pairs(F.base) do
        local x, y = X + p[1] * z, Y + p[2] * z
        local last
        for _, e in ipairs(P.flags) do
            if f.at[e] > v then break end
            if e.b == key then last = e end
        end
        local a = last and v - f.at[last] or 9
        local hit = fx and last and last.k ~= "a" and a < 0.6
        local r = o.r * z ^ 0.5 * (hit and 1 + 0.55 * exp(-a * 9) or 1)
        Seal(c, P.bg, key, bases[key], x, y, r, u, 1)
        if last then Plant(c, last.s, x + r * 0.95, y + r * 0.4, 36 * z ^ 0.45, (last.k == "t" or not fx) and 9 or a) end
        if hit then
            local col = COL[last.s]
            Ring(c, x, y, (20 + o.wave * Out(a / 0.5)) * z, col, 0.95 * (1 - Ease(a / 0.55)))
            Glow(c, x, y, 70 * z, col, 0.8 * (1 - a / 0.5))
            Sparks(c, x, y, a, EMBER[last.s], 16, 58 * z, last.i)
            Slash(c, x, y, 130 * z ^ 0.6, -0.6 + (last.i - 1) % 2 * 1.1, a)
        elseif fx and last and last.k == "a" and a < 0.5 then
            Sparks(c, x, y, a, BRASS, 7, 30 * z, last.i + 4, 0.5)
            Ring(c, x, y, (14 + 22 * Out(a / 0.3)) * z, BRASS, 0.6 * (1 - a / 0.5))
        end
        Say(c, BaseName(P, key), x, y + r + (bases[key].cont and 20 or 14) * z ^ 0.3, 14, "#fff2d1", 1, z ^ 0.45)
    end
    for _, d in ipairs(P.die) do
        if f.at[d] <= v then
            local q = Film.You(P, d.u)
            Put(c.skull, SKULL, X + q.x * z + 4, Y + q.y * z - 4, 20 * z ^ 0.4, 20 * z ^ 0.4, WHITE, 0.95)
        end
    end
    for _, h in ipairs(fx and P.hits or {}) do
        local a = v - f.at[h]
        if a < 0 then break end
        if a <= 0.6 then
            local q = Film.You(P, h.u)
            local x, y = X + (q.x + Rnd(h.i) * 40 - 20) * z, Y + (q.y + Rnd(h.i + 9) * 26 - 13) * z
            Slash(c, x, y, o.hot * z ^ 0.6, -0.8 + Rnd(h.i + 3) * 1.6, a)
            if o.runs then Sparks(c, x, y, a, BLOOD, 5, 20 * z, h.i, 0.45) end
        end
    end
    local q = Film.You(P, u)
    q.x, q.y = X + q.x * z, Y + q.y * z
    Grey(Put(c.me, ART .. "arrow", q.x, q.y, 28 * z ^ 0.45, 28 * z ^ 0.45, WHITE, q.dead and 0.6 or 1, -q.r), q.dead and 1 or 0)
    return X, Y, z, q
end

-- The film's own frame, over the picture above the bar.
local function Frame(V, VH, s, x, y, a)
    V.root:Show()
    V.film:SetScale(s)
    V.film:SetSize(W, VH)
    V.film:ClearAllPoints()
    V.film:SetPoint("CENTER", V.stage, "TOPLEFT", x / s, -y / s)
    V.film:SetAlpha(a)
end

-- The banners come together again; the loser's greys and falls, the winner's
-- slides to the middle. t: seconds since they closed.
local function Result(c, f, v, shut, t, fall, slide)
    local win = f.P.winner
    local function At(side) return W / 2 + (side == "Alliance" and -1 or 1) * (246 + (1 - shut) * 560) end
    if not win then
        for i, side in ipairs(SIDES) do
            Great(c, side, i, At(side), -6, 508, sin(v * 1.3 + i) * 0.004)
            Rod(c, At(side), 6, 508)
        end
        return
    end
    local lose = OTHER[win]
    if fall < 1 then
        Great(c, lose, 1, At(lose), -6 + fall * 900, 508, fall * (lose == "Horde" and 0.2 or -0.2), t > 0.08)
        if fall < 0.05 then Rod(c, At(lose), 6, 508) end
    end
    local x = Mix(At(win), W / 2, slide)
    Great(c, win, 2, x, -6, Mix(508, 580, slide), 0)
    Rod(c, x, 6, Mix(508, 592, slide))
end
local function Verdict(P)
    if not P.winner then return "LEFT EARLY", BONE end
    if P.winner == P.side then return "VICTORY", GOLD end
    return "DEFEAT", "#ff5a47"
end
-- the two scores, "1,740 to 2,000", landing at a
local function Tally(c, P, y, apart, size, a, fx)
    local x, h = Points(P, P.len)
    Say(c, Fmt(x), W / 2 - apart, y, size, INK.Alliance, 1, Crit(a, fx))
    Say(c, "to", W / 2, y + 2, 20, BONE, 1)
    Say(c, Fmt(h), W / 2 + apart, y, size, INK.Horde, 1, Crit(a, fx))
end

---------------------------------------------------------------------------
-- The whole match, at v
---------------------------------------------------------------------------

local PITCH = { 0.05, 0.03, 0.02 }
local function Opening(c, f, v, open, mid, fx)
    local P, dy = f.P, mid - 312
    if open <= 0 then Rect(c.ground, 0, 0, W, mid * 2, PITCH, 1) end
    Curtain(c, v, open, function(i) return (1 - Out((v - (i == 1 and 0.1 or 0.32)) / 0.42)) * 1040 end)
    local a, al = v - 0.8, 1 - Ease((v - FULL.open) / 0.2)
    local team, class = P.m.team or {}, P.m.teamC or {}
    local n = min(#team, 15)
    if a > 0 and al > 0 then
        Band(c, (n > 0 and 498 or 474) + dy, n > 0 and 860 or 640, n > 0 and 330 or 220, al * Ease(a * 7) * 0.93)
        Say(c, f.name:upper(), W / 2, (n > 0 and 416 or 450) + dy, 56, GOLD, al, Crit(a, fx), 900)
        local day = date("%B ", P.m.at or 0) .. tonumber(date("%d", P.m.at or 0))
        Say(c, day .. DOT .. "you fought for the " .. P.side, W / 2, (n > 0 and 460 or 496) + dy, 19, BONE, al * Ease((a - 0.35) * 5))
        for i = 1, n do -- who fought beside you, three to a row
            local row, col = floor((i - 1) / 3), (i - 1) % 3
            local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[class[team[i]] or ""]
            Say(c, Name(team[i]), W / 2 + (col - (min(3, n - row * 3) - 1) / 2) * 226, 494 + row * 24 + dy, 16,
                cc and ("#%02x%02x%02x"):format(cc.r * 255, cc.g * 255, cc.b * 255) or BONE,
                al * Ease((a - 0.6 - (i - 1) * 0.045) * 7), 1, 218)
        end
    end
    local b = v - FULL.open
    Say(c, P.gates and "THE GATES OPEN" or "YOU JOIN THE FIGHT", W / 2, mid - 12, 48, "#ffffff", Up(b, 0.75), Crit(b, fx))
end

local function Closing(c, f, v, shut, fin, mid, fx)
    local P, m = f.P, f.P.m
    local t, dy = fin - 2.4, mid - 312
    if shut >= 1 then Rect(c.ground, 0, 0, W, mid * 2, PITCH, 1) end
    Result(c, f, v, shut, t, Ease((t - 0.3) / 0.6), Out((t - 0.75) / 0.5))
    local e = t - 1.25
    if e <= 0 then return end
    Band(c, 462 + dy, 1010, 300, Ease(e * 7) * 0.96)
    local word, col = Verdict(P)
    Say(c, word, W / 2, 378 + dy, 62, col, 1, Crit(e, fx))
    if e > 0.3 then Tally(c, P, 430 + dy, 92, 34, e - 0.3, fx) end
    local held = Film.Bases(P, P.len)
    for i, p in ipairs(Battle.PLACES[P.bg]) do
        local q = e - 0.6 - (i - 1) * 0.1
        if q > 0 then
            Seal(c, P.bg, p.key, { own = held[p.key].own }, W / 2 + (i - 3) * 66, 482 + dy, 20 * (fx and 1 + 0.6 * exp(-q * 14) or 1), nil, 1)
        end
    end
    local figs = {}
    if m.kb then figs[#figs + 1] = Count(m.kb, "killing blow") end
    if m.hk then figs[#figs + 1] = Count(m.hk, "honorable kill") end
    if m.d then figs[#figs + 1] = Count(m.d, "death") end
    if m.dmg then figs[#figs + 1] = Fmt(m.dmg) .. " damage" end
    -- side by side with an even space between, whatever their lengths
    local wide = 34 * (#figs - 1)
    for _, s in ipairs(figs) do wide = wide + H.Width(s, 19) end
    local x = W / 2 - wide / 2
    for i, s in ipairs(figs) do
        local w, q = H.Width(s, 19), e - 1.25 - (i - 1) * 0.16
        if q > 0 then Say(c, s, x + w / 2, 536 + dy, 19, BONE, 1, Crit(q, fx)) end
        x = x + w + 34
    end
end

-- what's said over the field: each flag's, your deaths, your kills of this life
local function Calls(c, f, v, X, Y, z, me, fx)
    local P, k, h = f.P, z ^ 0.25, nil
    for _, q in ipairs(P.hits) do if f.at[q] <= v then h = q end end
    if h and v - f.at[h] < 0.9 and not me.dead then
        local a = v - f.at[h]
        Say(c, tostring(h.life), me.x + 22, me.y - 18, 18, GOLD, Up(a, 0.6), k * Crit(a, fx))
    end
    for _, m in ipairs(f.moms) do
        local a = v - m.v
        if a >= 0 and a <= 2 and m.e then
            local e, p = m.e, P.F.base[m.e.b]
            local x, y = X + p[1] * z, Y + p[2] * z - 52
            local al = Up(a, e.k == "a" and 0.9 or m.big and 1.5 or 1.1)
            Call(c, Film.Who(e), x, y, 22, INK[e.s], al, k * Crit(a, fx))
            local s, big = Film.Shout(e)
            if s and a > 0.16 then
                Call(c, s, x, y - 27, big and 27 or 18, big and FIRE or GOLD, al, k * Crit(a - 0.16, fx))
            end
        elseif a >= 0 and a <= 2 and m.d then
            Call(c, "YOU FELL", me.x, me.y - 36, 28, "#ff4a38", Up(a, 0.85), k * Crit(a, fx))
        end
    end
end

local function DrawFull(V, f, v, VH, fx)
    local P, u, mid = f.P, Film.Time(f, v), VH / 2
    local fin = v - f.over
    local open, shut = Ease((v - FULL.open - 0.1) / FULL.part), Ease((fin - 1.75) / 0.75)
    Frame(V, VH, 1, W / 2, mid, 1)
    V.box:SetShown(open > 0 and shut < 1)
    if open > 0 and shut < 1 then
        local down, hit = 9, nil -- the colour drains as you fall
        for _, d in ipairs(P.die) do if f.at[d] <= v then down = v - f.at[d] end end
        for _, m in ipairs(f.moms) do if m.v <= v and m.e and m.e.k ~= "a" then hit = m end end
        local since = hit and v - hit.v or 9
        local X, Y, z, me = Field(V, f, v, u, VH, down < 1.1 and 0.85 * (1 - Ease((down - 0.75) / 0.3)) or 0,
            fx and since < 0.25 and (1 - since / 0.25) * (hit.big and 6 or 3) or 0, fx, { r = 17, wave = 64, hot = 58, runs = true })
        Calls(V.field, f, v, X, Y, z, me, fx)
        local b, news = V.board, nil
        Board(b, f, u, v, Ease((v - 3.7) / 0.4) * (1 - shut), fx)
        for _, m in ipairs(f.moms) do if (m.l or m.near) and m.v <= v then news = m end end
        local a = news and fin <= 0 and v - news.v or 9
        if a < 2 and news.l then
            Say(b, ("THE %s TAKES THE LEAD"):format(news.l.s:upper()), W / 2, VH - 70, 32, INK[news.l.s], Up(a, 1), Crit(a, fx), 940)
            if news.l.n > 2 and a > 0.15 then Say(b, "lead change number " .. news.l.n, W / 2, VH - 38, 18, BONE, Up(a, 1)) end
        elseif a < 2 then
            Say(b, ("THE %s IS CLOSE TO WINNING"):format(news.near:upper()), W / 2, VH - 70, 30, INK[news.near], Up(a, 1.1), Crit(a, fx), 940)
        end
        if fin > 0 and P.winner then
            Say(b, ("THE %s WINS"):format(P.winner:upper()), W / 2, mid - 62, 52, INK[P.winner], Up(fin, 1.7), Crit(fin, fx), 940)
        end
    end
    if open < 1 then Opening(V.cur, f, v, open, mid, fx) end
    if shut > 0 then Closing(V.cur, f, v, shut, fin, mid, fx) end
    Clean(V)
end

---------------------------------------------------------------------------
-- One stop of a campaign, at v: it grows out of the door at dx, dy and
-- folds back into it
---------------------------------------------------------------------------

local function DrawCut(V, f, v, dx, dy, VH, fx)
    local P, cut, mid = f.P, f.cut, VH / 2
    local fin, shift = v - f.over, mid - 312
    local m = min(Ease(v / cut.grow), Ease((f.L - v) / OUT))
    Frame(V, VH, Mix(0.05, 1, m), Mix(dx, W / 2, m), Mix(dy, mid, m), C01(m * 5))
    local open = f.flat and 0 or Ease((v - cut.grow - cut.hold) / cut.part)
    local shut = f.flat and (fin > 0 and 1 or 0) or Ease(fin / f.close)
    V.box:SetShown(open > 0)
    if open > 0 then
        local c, u, hit = V.field, Film.Time(f, v), nil
        for _, q in ipairs(f.moms) do if q.v <= v then hit = q end end
        local a = hit and v - hit.v or 9
        local X, Y, z = Field(V, f, v, u, VH, 0, fx and a < 0.2 and (1 - a / 0.2) * 4 or 0, fx, { r = 19, wave = 46, hot = 50 })
        Board(V.board, f, u, v, open * (1 - Ease((fin - f.close) / 0.2)), fx)
        if hit and a < hit.h + 0.2 then
            local al, k = Up(a, hit.h - 0.1, 0.2), Crit(a, fx)
            local p = hit.b and P.F.base[hit.b]
            if hit.me then
                local y = Film.You(P, hit.u)
                p = { y.x, y.y }
            end
            if p then
                local x, y = X + p[1] * z, Y + p[2] * z
                if fx then
                    Ring(c, x, y, (20 + 60 * Out(a / 0.4)) * z, COL[hit.s], 1 - Ease(a / 0.45))
                    Slash(c, x, y, 130 * z ^ 0.6, -0.6, a)
                    Sparks(c, x, y, a, { 1, 0.75, 0.35 }, 16, 54 * z, floor(hit.u))
                end
                if hit.who then Call(c, hit.who, x, y - 48, 21, INK[hit.s], al, z ^ 0.25 * k) end
                Call(c, hit.text, x, y - (hit.who and 76 or 54), 28, FIRE, al, z ^ 0.25 * k)
            else
                Say(V.board, hit.text, W / 2, VH - 70, 34, INK[hit.s], al, k, 940)
            end
        end
    end
    local c = V.cur
    if open < 1 and shut <= 0 then
        Curtain(c, v, open)
        local a, al = v - cut.grow * 0.7, 1 - Ease((v - cut.grow - cut.hold + (f.flat and 0.18 or 0)) / 0.18)
        if a > 0 and al > 0 then
            Band(c, 454 + shift, 700, 190, al * Ease(a * 8) * 0.93)
            Say(c, f.name:upper(), W / 2, (cut.again and 438 or 454) + shift, 58, GOLD, al, Crit(a, fx), 640)
            if cut.again then
                Say(c, f.nth > 2 and f.nth .. " IN A ROW" or "BACK IN AGAIN", W / 2, 488 + shift, 23, BONE, al, Crit(a, fx))
            end
        end
    end
    if shut > 0 then
        local t = (fin - f.close) * (cut.quick or 1)
        Result(c, f, v, shut, t, Ease((t - 0.12) / 0.5), Out((t - 0.35) / 0.4))
        local e = t - 0.55
        if e > 0 then
            Band(c, 462 + shift, 1010, 280, Ease(e * 8) * 0.96)
            local word, col = Verdict(P)
            Say(c, word, W / 2, 396 + shift, 62, col, 1, Crit(e, fx))
            if e > 0.2 and P.m.score then Tally(c, P, 454 + shift, 96, 36, e - 0.2, fx) end
            if e > 0.45 then
                local g, bits = P.m, {}
                if g.hk then bits[#bits + 1] = Count(g.hk, "honorable kill") end
                if g.d then bits[#bits + 1] = Count(g.d, "death") end
                if (g.honor or 0) > 0 then bits[#bits + 1] = Fmt(g.honor) .. " honor" end
                if P.len > 0 then bits[#bits + 1] = Count(max(1, floor(P.len / 60 + 0.5)), "minute") end
                Say(c, table.concat(bits, DOT), W / 2, 508 + shift, 23, BONE, 1, Crit(e - 0.45, fx), 960)
            end
        end
    end
    Clean(V)
end

-- Film f at v seconds, on the view V in a stage SH high. dx, dy: where on
-- the stage a campaign's match opens from. fx: hits, sparks and shakes.
function Film.Draw(V, f, v, SH, fx, dx, dy)
    v = Clamp(v, 0, f.L)
    if f.full then return DrawFull(V, f, v, SH - BAR, fx) end
    return DrawCut(V, f, v, dx, dy, SH - BAR, fx)
end

---------------------------------------------------------------------------
-- What's heard between v0 and v1: the game's own sound kits, which obey the
-- replay's volume (a sound by file number wouldn't)
---------------------------------------------------------------------------

local KIT = { axe = 46, hit = 157, mace = 956, thunder = 3090, bell = 6595, gong = 4654, horn = 3439,
    flag = { Alliance = 8174, Horde = 8212 }, take = { Alliance = 8173, Horde = 8213 }, win = { Alliance = 8455, Horde = 8454 } }
function Film.Listen(f, v0, v1)
    local Play, P = ns.Replay.PlayKit, f.P
    local function At(t) return t > v0 and t <= v1 end
    if f.full then
        if At(0.42) or At(0.66) then Play(KIT.mace, 0.5) end
        if At(0.8) then Play(KIT.gong, 0.6) end
        if At(FULL.open) then Play(KIT.horn, 0.8) end
        for _, e in ipairs(P.flags) do
            if At(f.at[e]) then
                Play(e.k == "a" and KIT.flag[e.s] or KIT.take[e.s], e.k == "a" and 0.4 or 0.65)
                if e.k ~= "a" then Play(KIT.mace, 0.4) end
            end
        end
        for _, h in ipairs(P.hits) do if At(f.at[h]) then Play(h.i % 2 == 0 and KIT.axe or KIT.hit, 0.22) end end
        for _, d in ipairs(P.die) do
            if At(f.at[d]) then
                Play(KIT.mace, 0.8)
                Play(KIT.bell, 0.4)
            end
        end
        for _, l in ipairs(P.leads) do if At(f.at[l]) then Play(KIT.thunder, 0.3) end end
        if P.winner and At(f.over) then Play(KIT.win[P.winner], 0.9) end
        if At(f.over + 2.5) then Play(KIT.mace, 0.6) end
        if At(f.over + 3.65) then Play(KIT.thunder, 0.35) end
        return
    end
    local cut = f.cut
    if At(cut.grow * 0.7) then Play(KIT.gong, 0.6) end
    if not f.flat and At(cut.grow + cut.hold) then Play(KIT.horn, 0.7) end
    for _, e in ipairs(P.flags) do if e.k ~= "a" and At(f.at[e]) then Play(KIT.mace, 0.3) end end
    for _, m in ipairs(f.moms) do if At(m.v) then Play(m.me and KIT.hit or KIT.take[m.s], 0.8) end end
    if P.winner and At(f.over + 0.1) then Play(KIT.win[P.winner], 0.8) end
    if At(f.over + f.close + 0.2) then Play(KIT.mace, 0.6) end
    if At(f.over + f.close + 0.55) then Play(KIT.thunder, 0.35) end
end
