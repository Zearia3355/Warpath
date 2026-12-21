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
Plan.Clamp, Plan.Ease, Plan.Mix = Clamp, Ease, Mix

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
            out[#out + 1] = { kind = "kill", t = k.t, z = k.z, x = k.x, y = k.y, n = k.n, key = k.f or k.n, c = k.c, tag = k.tag,
                lv = k.lv, ra = k.ra, gu = k.gu }
        end
    end
    for _, k in ipairs(c.dl or {}) do
        if k.t and k.x and k.y and k.z and k.t >= since then
            out[#out + 1] = { kind = "death", t = k.t, z = k.z, x = k.x, y = k.y, n = k.n, key = k.f or k.n, c = k.c,
                lv = k.lv, ra = k.ra, gu = k.gu }
        end
    end
    for _, k in ipairs(c.other or {}) do
        if k.t and k.x and k.y and k.z and k.t >= since then
            out[#out + 1] = { kind = "fall", fell = k.how == "fall", t = k.t, z = k.z, x = k.x, y = k.y, cause = k.cause }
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

local function AddDeeds(src, t0, t1, list)
    local runs = {}
    for _, d in ipairs(list or {}) do
        if type(d) == "table" and d.t and d.t >= t0 and d.t <= t1 then
            local o
            if d.k == "run" and d.kind ~= "peek" then
                o = { kind = "run", t = d.t, stop = math.max(d.t, d.stop or d.t), z = d.z, n = d.name, dg = d.dg,
                    count = d.bosses or 0, last = d.last, deaths = d.deaths or 0, bosses = {} }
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
                    r.bosses[#r.bosses + 1] = { n = d.name, t = d.t }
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
                bg = m.bg, res = m.res, honor = m.honor, score = m.score, len = m.len, tl = m.tl }
            src.inside[#src.inside + 1] = o
            src.deeds[#src.deeds + 1] = o
        end
    end
end

local function Deeds(src, c, t0, t1)
    if c and c.deeds then -- a campaign that brought its own (sent by a friend)
        AddDeeds(src, t0, t1, c.deeds)
        return
    end
    if c and not Own(c) then return end
    AddDeeds(src, t0, t1, ns.Deeds and ns.Deeds.Between and ns.Deeds.Between(t0, t1))
    AddMatches(src, t0, t1)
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
    Deeds(src, c, c.start or 0, c.stop or time())
    return src
end

-- The last hours, across campaigns, from the trail (24 hours at most).
function Plan.FromRecent(hours)
    local since = time() - hours * 3600
    local src = { strokes = {}, events = {}, deeds = {}, inside = {}, trips = {}, day = Day(time()),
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
                    a.deck, b.deck = { ia, #a.p, kind }, { 1, ib, kind }
                end
            end
        end
        h.kind = h.kind or "teleport"
    elseif b.k == "g" and Dist(A, B) > 80 then
        h.kind = "spirit"
    elseif h.gap > 240 and not CITY[b.z] then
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

local LONG = { zeppelin = 3.4, boat = 3.4, hearth = 2.2, teleport = 2.2, spirit = 0.9, later = 1.15 }
-- 3.10 (Joe 2026-12-18, concept G): an item's hold is short; its toast
-- stays up TOAST_FOR seconds while the clock runs at TOAST_RATE, so it can
-- be read without the map freezing.
local HOLD = { kill = 1.25, death = 1.7, fall = 0.95, lvl = 1.7, gear = 0.6, roll = 0.6, bg = 3.2 }
Plan.HOLD = HOLD
Plan.TOAST_FOR, Plan.TOAST_RATE = 3.3, 0.35
-- 3.10 (Joe 2026-12-18, concept F): a burst of quests handed in (SPREE.n
-- or more within SPREE.t game seconds and SPREE.yd yards, nothing louder
-- between) is one moment, counted like a combo: a lead-in, each turn-in
-- in its turn (at most SPREE.max counted), the slam, a linger. After it
-- the clock walks the burst's own minutes SPREE.rush times quicker.
local SPREE = { n = 3, t = 300, yd = 600, max = 8, lead = 0.3, step = 0.42, slam = 0.45, linger = 1.15, rush = 4 }
Plan.SPREE = SPREE
-- a run's card stays longer for each boss it names
local function Hold1(e)
    if e.kind == "run" then return 2.6 + 0.55 * min(5, #e.bosses) end
    if e.kind == "spree" then return SPREE.lead + SPREE.step * min(#e.quests, SPREE.max) + SPREE.slam + SPREE.linger end
    return HOLD[e.kind] or 0
end
Plan.Hold1 = Hold1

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
    -- what stops the clock: fights, and the deeds that aren't quiet
    local stops = {}
    for _, e in ipairs(ev) do stops[#stops + 1] = e end
    for _, e in ipairs(S.deeds) do if not e.quiet then stops[#stops + 1] = e end end
    table.sort(stops, function(a, b) if a.t ~= b.t then return a.t < b.t end return (a.deed and 1 or 0) < (b.deed and 1 or 0) end)

    local foot = 0
    for _, s in ipairs(st) do
        if s.k ~= "f" and not CITY[s.z] then foot = foot + s.p[#s.p][3] - s.p[1][3] end
    end
    local fast = Clamp(foot / (stay and 26 or 36), 40, 700)
    local brisk = min(1, 14 / max(1, #ev)) ^ 0.6 -- many fights: each a little quicker
    local lastFight = ev[#ev] and ev[#ev].t or 1e12

    local K, u = { { 0, st[1].p[1][3] } }, 0
    local near = 1 -- first event that can still slow the clock
    local function Pace(t, top)
        while ev[near] and ev[near].t + 40 < t do near = near + 1 end
        local c = 0
        for i = near, #ev do
            local d = ev[i].t - t
            if d > 130 then break end
            d = d > 0 and d / 130 or -d / 40
            if d < 1 then c = max(c, Ease(1 - d) ^ 0.6) end
        end
        return exp(Mix(log(top), log(min(top, 24 / brisk)), c))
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
    local function Go(a, b, top)
        local n = max(1, math.ceil((b - a) / 3))
        local d = (b - a) / n
        for i = 1, n do
            local t = a + d * (i - 0.5)
            local du = d / Pace(t, (type(top) == "function" and top(t) or top) * Rush(t))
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
            local held = e.deed and Hold1(e) or HOLD[e.kind] * brisk
            Hold(held, max(t, e.t))
            e.u1 = u
            -- a toast's reading time; anything louder ends it
            if e.kind == "gear" or e.kind == "roll" then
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
    for i, s in ipairs(st) do
        local t0, t1 = s.p[1][3], s.p[#s.p][3]
        if i > 1 then
            local h = hops[s.p[1]]
            Fire(t0, true)
            local from = u
            if h then
                Hold(LONG[h.kind], max(t0, K[#K][2]))
                h.u0, h.u1 = from, u
            else
                Hold(Clamp((t0 - st[i - 1].p[#st[i - 1].p][3]) / 300, 0, 0.12), max(t0, K[#K][2]))
            end
        end
        local top = s.k == "f" and (s.home and 86 or 48) or CITY[s.z] and 1500 or fast * (s.home and 3 or 1)
        if s.deck then
            local r0, r1, usual = s.p[s.deck[1]][3], s.p[s.deck[2]][3], top
            top = function(t) return t >= r0 and t <= r1 and 70 or usual end
        end
        local t = max(t0, K[#K][2])
        while stops[nextEv] and stops[nextEv].t <= t1 do
            local e = stops[nextEv]
            if e.t > t then Go(t, e.t, top) end
            Fire(e.t)
            t = max(t, e.t)
        end
        if t1 > t then Go(t, t1, top) end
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

    -- the score, the streak, and who you keep meeting
    local k, d, run, fell, vs = 0, 0, 0, 0, {}
    for _, e in ipairs(ev) do
        local v = e.key and (vs[e.key] or { k = 0, d = 0 })
        if e.key then vs[e.key] = v end
        if e.kind == "kill" then
            k, run = k + 1, run + 1
            if v then v.k = v.k + 1 end
        elseif e.kind == "death" then
            d, e.ended, run = d + 1, run, 0
            if v then v.d = v.d + 1 end
        else
            fell = fell + (e.fell and 1 or 0)
            e.nth = fell
        end
        e.k, e.d, e.run = k, d, run
        if v then e.vk, e.vd = v.k, v.d end
        S.best = max(S.best or 0, run)
    end

    -- how far you'd gone by each moment, on foot and by air or sea
    local gone, walked, rode = {}, 0, 0
    for _, s in ipairs(st) do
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

    -- which zone's map is open: ones you only clip don't count
    local hot = {}
    for _, e in ipairs(ev) do hot[e.z] = true end
    for _, s in ipairs(st) do
        local long = s.p[#s.p][3] - s.p[1][3] >= 60
        if (long or stay or hot[s.z]) and (not S.maps[1] or S.maps[#S.maps].z ~= s.z) then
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
function Plan.You(S, u, out)
    out = out or {}
    local t = Plan.Time(S, u)
    out.t, out.h, out.s, out.f, out.deck = t, nil, nil, nil, nil
    for _, h in ipairs(S.hops) do
        if u >= h.u0 and u < h.u1 then
            local f, A, B = (u - h.u0) / (h.u1 - h.u0), h.A, h.B
            out.h, out.f = h, f
            if h.kind == "zeppelin" or h.kind == "boat" or h.kind == "spirit" then
                local e = Ease(f)
                out.x, out.y, out.a = Mix(A[1], B[1], e), Mix(A[2], B[2], e), atan2(B[2] - A[2], B[1] - A[1])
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
-- are one shot; a teleport is a cut.
local STEP = 0.1
Plan.STEP = STEP

local function Blur(a, sec, cuts)
    local n, r = #a, math.ceil(sec * 3 / STEP)
    local w, out = {}, {}
    for j = 0, r do w[j] = exp(-0.5 * (j * STEP / sec) ^ 2) end
    for i = 1, n do
        local s, c, cut = 0, 0, cuts and cuts[i]
        for j = max(1, i - r), min(n, i + r) do
            if not cuts or cuts[j] == cut then
                local k = w[abs(j - i)]
                s, c = s + a[j] * k, c + k
            end
        end
        out[i] = s / c
    end
    return out
end

function Plan.Film(S)
    local n = math.ceil(S.len / STEP) + 2
    local P, cuts, X, Y, Z, F = {}, {}, {}, {}, {}, {}
    local jumps = {}
    for _, h in ipairs(S.hops) do
        if h.kind == "hearth" or h.kind == "teleport" then jumps[#jumps + 1] = (h.u0 + h.u1) / 2 end
    end
    for i = 1, n do
        local u, c = (i - 1) * STEP, 0
        P[i] = Plan.You(S, u)
        for _, j in ipairs(jumps) do if u >= j then c = c + 1 end end
        cuts[i] = c
    end
    -- shots: fights close in time and place
    local shots = {}
    for _, e in ipairs(S.ev) do
        local a, b, l = e.u - 2.3, e.u + (e.kind == "death" and 2.3 or 1.9), shots[#shots]
        if l and a - l.b < 2 and Dist({ l.lx, l.ly }, { e.px, e.py }) < 700 then
            l.b, l.lx, l.ly = b, e.px, e.py
            l.x0, l.x1, l.y0, l.y1 = min(l.x0, e.px), max(l.x1, e.px), min(l.y0, e.py), max(l.y1, e.py)
        else
            shots[#shots + 1] = { a = a, b = b, lx = e.px, ly = e.py, x0 = e.px, x1 = e.px, y0 = e.py, y1 = e.py }
        end
    end
    -- a deed's card: the camera comes in on the spot and holds there (no
    -- letterbox; that's for fights)
    local looks = {}
    for _, e in ipairs(S.deeds or {}) do
        if e.kind == "spree" then
            -- in close on the hub, you a little under the middle so the count stands over you (concept F)
            looks[#looks + 1] = { a = e.u - 0.75, b = e.u1, x = e.px, y = e.py - 60, w = 1100 }
        elseif not e.quiet then looks[#looks + 1] = { a = e.u - 0.9, b = e.u1, x = e.px, y = e.py, w = (e.kind == "run" or e.kind == "bg") and 1300 or 1800 } end
    end
    local stay = S.stay and Plan.Rect(S.stay)
    local at, lk = 1, 1
    for i = 1, n do
        local u, p = (i - 1) * STEP, P[i]
        local x0, x1, y0, y1 = p.x, p.x, p.y, p.y
        for j = max(1, i - 12), min(n, i + 32) do
            if cuts[j] == cuts[i] then
                local q = P[j]
                x0, x1, y0, y1 = min(x0, q.x), max(x1, q.x), min(y0, q.y), max(y1, q.y)
            end
        end
        local base = 2600
        if p.h and (p.h.kind == "zeppelin" or p.h.kind == "boat") then base = 9000
        elseif p.deck or (p.s and p.s.k == "f") then base = 6500
        elseif p.s and CITY[p.s.z] then base = 950 end
        local w = max(x1 - x0, (y1 - y0) * 1.5) * 1.45 + base
        local x, y = Mix((x0 + x1) / 2, p.x, 0.35), Mix((y0 + y1) / 2, p.y, 0.35)
        while shots[at] and shots[at].b < u do at = at + 1 end
        local s = shots[at]
        if s and u >= s.a then
            x, y = Mix((s.x0 + s.x1) / 2, p.x, 0.4), Mix((s.y0 + s.y1) / 2, p.y, 0.4)
            w = max(s.x1 - s.x0, (s.y1 - s.y0) * 1.5) * 1.7 + 1150
            F[i] = 1
        else
            F[i] = 0
            while looks[lk] and looks[lk].b < u do lk = lk + 1 end
            local o = looks[lk]
            if o and u >= o.a then x, y, w = o.x, o.y, o.w end
        end
        if stay then
            w = min(w, stay.w * 0.94)
            x, y = Clamp(x, stay.x + w / 2, stay.x + stay.w - w / 2), Clamp(y, stay.y + w / 3, stay.y + stay.h - w / 3)
        end
        X[i], Y[i], Z[i] = x, y, log(Clamp(w, 950, 30000))
    end
    X, Y = Blur(X, 0.7, cuts), Blur(Y, 0.7, cuts)
    -- take the edge off repeated swings in and out
    local calm, near = Blur(Z, 5, cuts), Blur(Z, 0.9, cuts)
    local need = {}
    for i = 1, n do
        local z = Mix(near[i], max(near[i], calm[i]), 0.35)
        -- and never lose you from the frame
        need[i] = max(z, log(max(1, abs(P[i].x - X[i]) * 2.7, abs(P[i].y - Y[i]) * 4.2)))
    end
    local wide = {}
    for i = 1, n do
        local m = need[i]
        for j = max(1, i - 4), min(n, i + 4) do if cuts[j] == cuts[i] then m = max(m, need[j]) end end
        wide[i] = m
    end
    Z = Blur(wide, 0.35, cuts)
    if stay then
        local top = log(stay.w * 0.97)
        for i = 1, n do Z[i] = min(Z[i], top) end
        Z = Blur(Z, 0.3, cuts)
        for i = 1, n do
            local w = exp(Z[i])
            X[i] = Clamp(X[i], stay.x + w / 2, stay.x + stay.w - w / 2)
            Y[i] = Clamp(Y[i], stay.y + w / 3, stay.y + stay.h - w / 3)
        end
        X, Y = Blur(X, 0.4, cuts), Blur(Y, 0.4, cuts)
    end
    S.cam = { x = X, y = Y, z = Z, f = Blur(F, 0.28), cuts = cuts, n = n }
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
    local g = c.cuts[a] == c.cuts[b] and f or 0
    return Mix(c.x[a], c.x[b], g), Mix(c.y[a], c.y[b], g), exp(Mix(c.z[a], c.z[b], g)), Mix(c.f[a], c.f[b], f)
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
            if e.kind == "kill" then v.k = v.k + 1 else v.d = v.d + 1 end
            v.u = e.u
            table.insert(list, 1, v)
        end
    end
    return list
end
