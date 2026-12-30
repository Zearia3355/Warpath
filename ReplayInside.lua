-- Warpath: ReplayInside
-- A dungeon run in the replay (Joe, 2026-12-21, "Into the Map"): the door
-- opens on a painting of the place, which becomes the dungeon's own floor
-- map; your arrow and your group run it from room to room in the order the
-- bosses fell; each boss shows only as they fall, with a pause for what they
-- dropped; and it folds back into the door. ReplayPlaces.lua has the rooms.
--
-- A run the rooms don't cover keeps the card (ReplayHud.lua, Deed).
local ADDON, ns = ...
local C = ns.C
local Plan, D, H, Places = ns.ReplayPlan, ns.ReplayDraw, ns.ReplayHud, ns.ReplayPlaces

local I = {}
ns.ReplayInside = I

local W, MAPH, ART = D.W, 668, D.ART
local C01, Rnd, Take, Done, Box, Pool = D.C01, D.Rnd, D.Take, D.Done, D.Box, D.Pool
local Clamp, Ease, Mix = Plan.Clamp, Plan.Ease, Plan.Mix
local floor, sin, cos, exp, min, max, sqrt = math.floor, math.sin, math.cos, math.exp, math.min, math.max, math.sqrt
local atan2, abs = math.atan2, math.abs
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local DOT = "   \194\183   "
local GOLD, CREAM, LAST = "#ffd100", "#efe2c2", "#ffb21e"

local function Out(v) return 1 - (1 - C01(v)) ^ 3 end

---------------------------------------------------------------------------
-- When everything happens, in seconds from the door
---------------------------------------------------------------------------

-- Corners cut twice, and how far along each point is.
local function Smooth(p)
    for _ = 1, 2 do
        local o = { p[1] }
        for i = 2, #p do
            local a, b = p[i - 1], p[i]
            if i > 2 then o[#o + 1] = { Mix(a[1], b[1], 0.22), Mix(a[2], b[2], 0.22) } end
            if i < #p then o[#o + 1] = { Mix(a[1], b[1], 0.78), Mix(a[2], b[2], 0.78) } end
        end
        if #p > 1 then o[#o + 1] = p[#p] end
        p = o
    end
    local far = { 0 }
    for i = 2, #p do far[i] = far[i - 1] + sqrt((p[i][1] - p[i - 1][1]) ^ 2 + (p[i][2] - p[i - 1][2]) ^ 2) end
    p.far = far
    return p
end

-- The point f (0 to 1) of the way along p: x, y, the way it faces, and the
-- index of the point it's heading for.
local function Along(p, f)
    if #p < 2 then return p[1][1], p[1][2], 0, 1 end
    local far = p.far
    local d, i = far[#p] * C01(f), 2
    while i < #p and far[i] < d do i = i + 1 end
    local a, b = p[i - 1], p[i]
    local q = C01((d - far[i - 1]) / max(1e-6, far[i] - far[i - 1]))
    return Mix(a[1], b[1], q), Mix(a[2], b[2], q), atan2(b[2] - a[2], b[1] - a[1]), i
end
-- a way in two at the point f along it
local function Split(p, f)
    local x, y, _, n = Along(p, f)
    local one, two = {}, { { x, y } }
    for i, q in ipairs(p) do
        if i < n then one[#one + 1] = q else two[#two + 1] = q end
    end
    one[#one + 1] = { x, y }
    for _, o in ipairs({ one, two }) do
        o.far = { 0 }
        for i = 2, #o do o.far[i] = o.far[i - 1] + sqrt((o[i][1] - o[i - 1][1]) ^ 2 + (o[i][2] - o[i - 1][2]) ^ 2) end
    end
    return one, two
end
-- how much of a way is behind you, f of its time in
local function Stride(f) return Ease(f) * 0.6 + 0.4 * f end

-- The painting is open at OPEN and turns into the map from TURN; you set off
-- at INTRO. After the last boss's pause: the whole floor (BACK seconds to pull
-- back), how it ended (READ seconds), and out the way you came in: the way in
-- backwards (Joe 2026-12-22, intro and outro mirror each other), OUT times
-- quicker (he found it a little slow in game). The way in is shorter on a day
-- of many dungeons, and a glimpse for a place this replay has already shown.
local WAY = { full = { open = 0.5, turn = 2.6, intro = 3.2 }, short = { open = 0.4, turn = 1.5, intro = 2.1 },
    brief = { open = 0.3, turn = 0.6, intro = 1.15 } }
local BACK, READ, OUT = 0.9, 1.5, 1.6
I.WAY, I.OUT, I.BACK = WAY, OUT, BACK

-- What a boss dropped that's worth a look, best first, four at most: rare or
-- better, anything won on Need, and greens you could wear or learn. Tokens
-- and reagents rolled on Greed stay out, as they do from the toasts.
local GEAR = { [2] = true, [4] = true, [9] = true } -- weapon, armour, recipe
local function Loot(e, boss, name)
    local out = {}
    for i, d in ipairs(e.log and e.log.drops or {}) do
        local id = type(d.item) == "string" and tonumber(d.item:match("item:(%d+)"))
        if id and d.boss and (d.boss == boss or d.boss == name) then
            local info, class = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, nil
            if info then class = select(6, info(id)) end
            local q = d.q or 0
            if q >= 3 or d.wkind == "need" or (q == 2 and GEAR[class or 0]) then
                out[#out + 1] = { id = id, link = d.item, q = d.q, n = d.item:match("%[(.-)%]") or "Loot", me = d.me,
                    who = d.winner, class = d.wclass, roll = d.wroll, how = d.wkind,
                    sort = q * 1000 + (d.me and 100 or 0) + (d.wkind == "need" and 50 or 0) - i }
            end
        end
    end
    table.sort(out, function(a, b) return a.sort > b.sort end)
    for i = #out, 5, -1 do out[i] = nil end
    return out
end

-- The drop off this boss you and somebody else both wanted, as everyone's dice
-- (ReplayDice.lua): the best of them, and it's always among what's shown.
local function Fought(e, boss, name, loot)
    local best
    for _, d in ipairs(ns.ReplayDice and e.log and e.log.drops or {}) do
        if d.boss and (d.boss == boss or d.boss == name) then
            local p = ns.ReplayDice.Plan(d)
            if p and (not best or (p.q or 0) > (best.q or 0) or (p.q == best.q and #p.who > #best.who)) then best = p best.drop = d end
        end
    end
    if not best then return nil end
    for _, d in ipairs(loot) do if d.id == best.id then return best end end
    local d = best.drop
    loot[min(#loot + 1, 4)] = { id = best.id, link = d.item, q = d.q, n = best.n, me = d.me, who = d.winner, class = d.wclass,
        roll = d.wroll, how = d.wkind, sort = 0 }
    return best
end
-- the dice wait for the kill to land; what's said and dropped waits for them,
-- so nothing gives away who won
local DICE_AT = 0.95

-- How long you stand over a boss before moving on: longer with loot or
-- something to say, a little shorter in a long run.
local function Pause(n, loot, tag)
    return (n > 6 and 0.7 or 0.85) + (tag and 0.25 or 0) + (#loot > 0 and (n > 6 and 0.6 or 0.8) + 0.1 * #loot or 0)
end

local RED, FIRE, EPIC, SPEED = "#ff4a38", "#ff9a3c", "#c77dff", "#7dff9b"
local function MMSS(s) return ("%d:%02d"):format(floor(s / 60), floor(s % 60)) end

-- The one thing worth shouting about a kill, or nil: a level gained on it, the
-- end of your fastest clear, a
-- boss that took more than one try, your quickest there, an epic, a perfect
-- roll, or bosses falling within 45 seconds of each other.
local CHAIN = { nil, "DOUBLE KILL", "TRIPLE KILL", "QUAD KILL" }
local function Tag(k)
    if k.lvl then return "LEVEL " .. k.lvl, GOLD end
    if k.record then return "YOUR FASTEST CLEAR", SPEED end
    if k.try > 1 then return "DOWN ON TRY " .. k.try, FIRE end
    if k.quick then return "YOUR FASTEST YET", SPEED end
    for _, d in ipairs(k.loot) do if (d.q or 0) >= 4 then return "EPIC DROP", EPIC end end
    for _, d in ipairs(k.loot) do if d.me and d.roll == 100 then return "PERFECT 100", GOLD end end
    if k.chain > 1 then return CHAIN[k.chain] or k.chain .. " IN A ROW", FIRE end
end

-- A raid's boss gets more than one line, one after the other, each pushing the
-- last one up (Joe, 2026-12-22: "raid-accolades and other commentary"). They
-- say only what's known by the time that boss falls.
local SAYS, STEP = 4, 0.55
local function Says(k)
    local out, epics, pick, mine = {}, 0, nil, nil
    local function Add(text, col) if #out < SAYS then out[#out + 1] = { text, col } end end
    for _, d in ipairs(k.loot) do
        if (d.q or 0) >= 4 then
            epics = epics + 1
            if d.me then mine = d end
            if d.how == "need" and d.roll and (d.roll <= 10 or d.roll >= 98) and not pick then pick = d end
        end
    end
    if k.lvl then Add("LEVEL " .. k.lvl, GOLD) end
    if k.first and k.try == 1 and k.sure then Add("FIRST KILL, FIRST TRY", GOLD)
    elseif k.first then Add("FIRST KILL", GOLD) end
    if k.try > 1 then Add("DOWN ON TRY " .. k.try, FIRE) end
    if k.quick then Add("OUR FASTEST YET", SPEED) end
    if k.long then Add("LONGEST FIGHT SO FAR", CREAM) end
    -- (nearly every raid boss drops an epic, and the drops name it)
    if mine then Add("AN EPIC FOR YOU", EPIC) elseif epics >= 3 then Add(epics .. " EPICS", EPIC) end
    if pick and not mine then
        Add("WON WITH A " .. pick.roll, CREAM)
        -- it's the one the drops name, then
        for i, d in ipairs(k.loot) do if d == pick then table.remove(k.loot, i) break end end
        table.insert(k.loot, 1, pick)
    end
    for _, d in ipairs(k.loot) do if d.me and d.roll == 100 then Add("PERFECT 100", GOLD) break end end
    return #out > 0 and out or nil
end

-- How long a boss gets in a lap of a place you've already seen: a beat, or
-- a moment when there's something to shout about. Each further lap goes
-- quicker than the last (Joe, 2026-12-22), down to a flicker;
-- what's worth stopping for still gets its moment. From the third on (QUICK)
-- the bosses only stamp in: no names, no flashes, one count on top.
local BRIEF, SHOUT = 0.24, 0.62
local TRIM = 0.25 -- off a dungeon boss with drops, in real seconds (ReplayRead.lua)
local QUICK = 3
-- A level gained stops the run for the game's own ding (Joe, 2026-12-22: it
-- was "not given a moment to breathe"), on the walk or over the boss.
local DING, DINGED = 2.2, 1.1
-- The second already goes nearly at the fourth's pace: it "wasn't quite fast
-- enough", the last ones were right (Joe, 2026-12-29).
local EARLY = { 1, 0.6, 0.57 }
local function Hurry(n) return EARLY[n] or max(0.1, 0.74 ^ (n - 2)) end

-- What a run shows, or nil when a boss of it has no room on the maps.
-- e.laps: runs of the same place in a row, played one after another.
function I.Plan(e)
    local place = e.dg and Places.BY[e.dg]
    if not place or #e.bosses == 0 then return nil end
    local laps = e.laps or { { t = e.t, stop = e.stop, len = e.stop - e.t, bosses = e.bosses, log = e.log or {} } }
    if place.free then
        local all, had = {}, {}
        for _, b in ipairs(e.bosses) do
            if not had[b.n or "?"] then all[#all + 1], had[b.n or "?"] = b, true end
        end
        place = Places.Open(place, all)
    end
    local n, seg, raw = #e.bosses, {}, 0
    local lapNo, brief = 1, e.again and true or false
    local raid = place.raid or place.ends or laps[1].log and laps[1].log.raid
    -- (e.nth: how many laps of it this replay has already shown; e.again: this
    -- stop is one more, and not the last one going on)
    local hurry, quick, nth = 1, false, e.again and e.nth or 0
    local fastest
    for li, lap in ipairs(laps) do if lap.log and lap.log.fastest then fastest = li end end
    local function Push(s)
        s.lap, s.brief, s.quick, s.hurry = lapNo, brief, quick, hurry
        seg[#seg + 1] = s
        if lapNo == 1 then raw = raw + (s.d or 0) end
    end
    local DL = ns.DungeonLore
    local at, lx, ly, lf
    local shown = {}
    if place.lead then
        local p = {}
        for i = 2, #place.lead, 2 do p[#p + 1] = { place.lead[i], place.lead[i + 1] } end
        lf, lx, ly = place.lead[1], p[#p][1], p[#p][2]
        Push({ t = "go", f = lf, p = Smooth(p), d = 0.5 })
    end
    local function RoomOf(name)
        local room = Places.Room(place, name)
        if not room and DL and DL.CanonicalBoss then
            name = DL.CanonicalBoss(e.dg, e.n, name) or name
            room = Places.Room(place, name)
        end
        return room, name
    end
    local names, pops, lvls, haul, clears = {}, {}, {}, {}, 0
    local longest, timed = 0, 0
    for li, lap in ipairs(laps) do
    local log, from = lap.log or {}, #names
    lapNo = li
    if li > 1 then brief, at = true, nil end
    hurry, quick = Hurry(nth + li), nth + li >= QUICK
    -- where the run stopped, in order: each boss that fell, with the tries it
    -- took, and each you tried and left standing
    local stops, prev = {}, nil
    for i, b in ipairs(lap.bosses) do
        local room, name = RoomOf(b.n or "?")
        if not room then return nil end
        names[from + i] = name
        local k = { b = i, t = b.t, room = room, name = name, fails = 0, chain = 1, loot = Loot({ log = log }, b.n, name) }
        k.dice = Fought({ log = log }, b.n, name, k.loot)
        if prev and b.t - prev.t <= 45 then k.chain = prev.chain + 1 end
        for _, d in ipairs(k.loot) do shown[d.id] = true end
        -- a raid's own record: whether you'd ever killed it, and for a night
        -- from before the pulls were kept, its fight and its wipes
        local rec = log.known and log.known[name]
        if rec then
            k.first, k.sure = abs(rec.first - b.t) <= 120, #(log.pulls or {}) > 0 or rec.wipes ~= nil
            if #(log.pulls or {}) == 0 then k.dur, k.fails = rec.dur, rec.wipes or 0 end
        end
        stops[i], prev = k, k
    end
    for _, q in ipairs(log.pulls or {}) do
        local room, name = RoomOf(q.name)
        local s
        for _, x in ipairs(stops) do
            if not q.reset and x.name == name and (not x.b or q.t <= x.t) then s = x break end
        end
        if not s and room and not q.kill and not q.reset then   -- (a reset: nobody wiped, nothing to show)
            s = { t = q.t, room = room, name = name, fails = 0 }
            stops[#stops + 1] = s
        end
        if s and q.kill then
            s.dur, s.pull = q.dur, q.t
            local best = log.best and log.best[name]
            s.quick = best and q.dur and q.dur < best
        elseif s then
            s.fails, s.lost, s.from, s.to = s.fails + 1, q.dur, s.from or q.t, q.t + (q.dur or 0)
        end
    end
    table.sort(stops, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        return (a.b or 0) < (b.b or 0)
    end)
    for _, l in ipairs(e.lvls or {}) do
        local on
        for _, s in ipairs(stops) do
            if s.b and not on and abs(l.t - s.t) <= 4 then on, s.lvl = true, l.lvl end
        end
        if on then lvls[l.lvl] = true end
    end
    -- (pops: the words between the bosses)
    for i, s in ipairs(stops) do
        local room = s.room
        local pts, moved = Places.Route(place, at, room)
        local long = 0
        for j = 2, #pts do long = long + sqrt((pts[j][1] - pts[j - 1][1]) ^ 2 + (pts[j][2] - pts[j - 1][2]) ^ 2) end
        local p = Smooth(pts)
        if lf and (moved or not at) then
            Push({ t = "fly", f = room.f, from = lf, x = lx, y = ly, p = p, again = li > 1 and i == 1 and li or nil,
                set = li > 1 and i == 1 and max(0.22, 0.9 * hurry) or max(0.12, (lf ~= room.f and 0.45 or 0.3) * hurry) })
        end
        -- the walk, in pieces where a level was gained on the way: ways = {
        -- { from, to (shares of its time), the piece } }
        local since = i > 1 and stops[i - 1].t or lap.t
        local function Share(when)
            if when <= since or when > s.t or (s.from and when >= s.from and when <= s.to + 5) then return nil end
            return Clamp((when - since) / max(1, s.t - since), 0.15, 0.9)
        end
        local ways, rest, done = {}, p, 0
        local walk = Clamp(long / (n < 4 and 620 or 760), 0.16, 1.5)
        local function Walk(piece, to)
            local go = { t = "go", f = room.f, p = piece, d = max(0.16, walk * (to - done)) }
            Push(go)
            ways[#ways + 1] = { done, to, go }
            done = to
        end
        for _, l in ipairs(e.lvls or {}) do
            local on = not lvls[l.lvl] and Share(l.t)
            if on then
                lvls[l.lvl] = true
                on = max(on, done + 0.05)
                local one, two = Split(rest, min(1, (on - done) / (1 - done)))
                Walk(one, on)
                rest = two
                local at2 = one[#one]
                local up = { t = "lvl", f = room.f, p = one, x = at2[1], y = at2[2], set = brief and 1.6 or DING }
                Push(up)
                pops[#pops + 1] = { seg = up, ding = true, text = "LEVEL " .. l.lvl }
            end
        end
        Walk(rest, 1)
        local go = ways[1][3]
        if s.fails > 0 then
            -- wiped: the word lands where you stood, once for each time, and
            -- you run back from the door
            local w = { t = "wipe", f = room.f, p = p, x = room.x, y = room.y, set = 0.9 + 0.28 * (min(s.fails, 6) - 1) }
            Push(w)
            pops[#pops + 1] = { seg = w, wipe = s.fails, sub = s.lost and s.lost > 0 and "after " .. MMSS(s.lost) }
            if s.b then
                local back = Smooth((Places.Route(place, nil, room)))
                Push({ t = "fly", f = room.f, from = room.f, x = room.x, y = room.y, p = back, set = 0.35 })
                Push({ t = "go", f = room.f, p = back, set = Clamp(back.far[#back] / 1300, 0.2, 0.7) })
            end
        end
        -- a raid's night as it goes: how many went in, how many bosses are
        -- down, another hour gone
        if raid and not brief then
            local text
            local hour = floor((s.t - lap.t) / 3600)
            if i == 1 and li == 1 and nth == 0 and #(e.who or {}) >= 9 then text = #e.who + 1 .. " STRONG"
            elseif i > 1 and i - 1 < #stops and (i - 1 == 3 or (i - 1) % 5 == 0) and stops[i - 1].b then text = i - 1 .. " DOWN"
            elseif i > 1 and hour > floor((stops[i - 1].t - lap.t) / 3600) then text = "HOUR " .. hour + 1 end
            if text then
                go.set = max(go.d, 1.15)
                pops[#pops + 1] = { seg = go, at = 0.12, text = text, col = CREAM, size = 32 }
            end
        end
        -- on the way: where you died
        for _, off in ipairs(log.died or {}) do
            local on = Share(lap.t + off)
            for _, w in ipairs(ways) do
                if on and on <= w[2] then
                    pops[#pops + 1] = { seg = w[3], at = (on - w[1]) / (w[2] - w[1]), text = "YOU DIED", col = RED, size = 30, skull = true }
                    break
                end
            end
        end
        if s.b then
            s.try, s.last = s.fails + 1, i == #stops and li == #laps
            s.record = fastest == li and s.b == #lap.bosses
            if brief then s.quick, s.chain = nil, 1 end -- only what's worth slowing for
            if raid and not brief then
                s.long = s.dur and s.dur > longest and timed >= 2
                longest, timed = max(longest, s.dur or 0), timed + (s.dur and 1 or 0)
                s.says = Says(s)
                s.tag = s.says and s.says[1][1]
            else
                s.tag, s.tcol = Tag(s)
            end
            s.when = s.dur and s.dur > 0 and MMSS(s.dur) or s.t > lap.t and MMSS(s.t - lap.t) .. " in" or nil
            local set = Pause(#lap.bosses, s.loot, s.tag)
            -- a raid's boss is a rare thing: stay longer over it
            if raid then set = 1.7 + STEP * max(0, #(s.says or {}) - 1) + (#s.loot > 0 and 0.9 + 0.12 * #s.loot or 0) end
            -- the first runs' drops were up "a bit too long" (Joe, 2026-12-29)
            s.trim = #s.loot > 0 and not raid and not brief and TRIM or nil
            set = set - (s.trim or 0)
            if brief then
                -- what it dropped waits for the end, but for an epic or a won 100
                local big = s.tag == "EPIC DROP" or s.tag == "PERFECT 100"
                if not big then
                    for _, d in ipairs(s.loot) do haul[#haul + 1] = d end
                    s.loot, set = {}, s.tag and SHOUT or s.last and 0.5 or BRIEF * hurry
                    s.plain = quick and not s.tag and not s.last
                end
            else
                for _, d in ipairs(s.loot) do haul[#haul + 1] = d end
            end
            if s.lvl then set = max(set + (brief and 0 or DINGED), 1.6) end
            if quick then s.dice = nil end -- (a place seen twice already goes by too fast for them)
            if s.dice then
                s.diceAt = DICE_AT + (s.lvl and DINGED or 0)
                s.late = s.diceAt + s.dice.L - 0.26
                set = max(set, 0.9) + s.late
            end
            Push({ t = "kill", f = room.f, p = p, s = s, x = room.x, y = room.y, set = set })
        end
        at, lf, lx, ly = room, room.f, room.x, room.y
    end
    end
    -- a short run is walked, a long one goes quicker between its bosses
    local k = min(1.05, 2.05 / raw + 0.42)
    local way = WAY[e.pace or "full"]
    local v = way.intro
    for _, s in ipairs(seg) do
        s.d = s.set and (s.brief and s.t == "fly" and not s.again and s.set * 0.6 or s.set)
            or s.brief and max(0.1 * s.hurry, s.d * k * 0.55 * s.hurry) or s.d * k
        s.a = v
        v = v + s.d
        s.z = v
    end
    -- the floors in turn, and the bosses
    local vis, kills = {}, {}
    for _, s in ipairs(seg) do
        local l = vis[#vis]
        if not l or l.f ~= s.f then
            vis[#vis + 1] = { f = s.f, a = s.a, z = s.z, from = l and l.f, d = l and s.d or 0 }
        else
            l.z = s.z
        end
        if s.t == "kill" then
            local b = s.s
            kills[#kills + 1] = { lap = s.lap, brief = s.brief, trim = b.trim, plain = b.plain, a = s.a, f = s.f, x = s.x, y = s.y, name = b.name, up = b.name:upper(),
                face = Places.Face(place, b.name), last = b.last, hold = s.d, loot = b.loot, dice = b.dice, diceAt = b.diceAt, late = b.late, says = b.says, lvl = b.lvl, tag = b.tag, tcol = b.tcol, when = b.when }
        end
    end
    for _, q in ipairs(pops) do
        local s = q.seg
        q.f, q.a, q.hold, q.lap = s.f, s.a, (q.wipe or q.ding) and s.d or 1.7, s.lap
        if q.at then
            q.a = s.a + q.at * s.d
            q.x, q.y = Along(s.p, Stride(q.at))
        else
            q.x, q.y = s.x, s.y
        end
    end
    table.sort(pops, function(a, b) return a.a < b.a end)
    -- one said on the way stays as you walk on, until there's something else to read
    for i, q in ipairs(pops) do
        if not (q.wipe or q.ding) then
            local to = pops[i + 1] and pops[i + 1].a or 1e9
            for _, k in ipairs(kills) do if k.a > q.a then to = min(to, k.a) end end
            q.hold = Clamp(to - q.a + 0.1, 0.95, q.hold)
        end
    end
    -- what each stay on a floor covers: one still shot frames all of it
    for _, l in ipairs(vis) do
        local b = { 1e9, 1e9, -1e9, -1e9 }
        for _, s in ipairs(seg) do
            if s.a >= l.a and s.z <= l.z and s.f == l.f then
                for _, q in ipairs(s.p) do
                    b[1], b[2], b[3], b[4] = min(b[1], q[1]), min(b[2], q[2]), max(b[3], q[1]), max(b[4], q[2])
                end
            end
        end
        l.box = b
        -- what the camera leans to: where you come in, then each way and
        -- the room at its end; and when you stand over something
        l.look, l.near = {}, {}
        for _, s in ipairs(seg) do
            if s.a >= l.a and s.z <= l.z and s.f == l.f then
                local q = s.p[#s.p]
                if #l.look == 0 then l.look[1] = { -1e9, s.p[1][1], s.p[1][2] } end
                if s.quick then
                    -- a quick lap is watched from where all of it shows
                    if l.look[#l.look].lap ~= s.lap then
                        l.look[#l.look + 1] = { s.a - 0.2, (b[1] + b[3]) / 2, (b[2] + b[4]) / 2, lap = s.lap }
                    end
                elseif s.t == "go" then
                    -- the middle of the way first, so a long way round stays in view
                    local c = { 1e9, 1e9, -1e9, -1e9 }
                    for _, o in ipairs(s.p) do
                        c[1], c[2], c[3], c[4] = min(c[1], o[1]), min(c[2], o[2]), max(c[3], o[1]), max(c[4], o[2])
                    end
                    l.look[#l.look + 1] = { s.a - 0.2, (c[1] + c[3]) / 2, (c[2] + c[4]) / 2 }
                    l.look[#l.look + 1] = { s.a + 0.75 * s.d, q[1], q[2] }
                end
                if not s.quick and (s.t == "kill" or s.t == "wipe" or s.t == "lvl") then l.near[#l.near + 1] = { s.a, s.t == "kill" and s.s.last and 1e9 or s.z } end
            end
        end
    end
    -- how it ends: cleared, or as far as you got. A raid's last boss is in its
    -- place; where nobody knows the last boss, nothing claims it's cleared
    local wing
    if DL and DL.ActiveWing then
        local _, w = DL.ActiveWing(e.dg, e.n, names)
        wing = w
    end
    local len, best = 0, 1e9
    for _, lap in ipairs(laps) do
        local clear
        for _, b in ipairs(lap.bosses) do
            local _, name = RoomOf(b.n or "?")
            if place.ends then clear = clear or name == place.ends
            elseif DL and DL.IsEnd and DL.Adopt(e.dg, e.n) and DL.IsEnd(e.dg, e.n, name) then clear = true end
        end
        len = len + (lap.len or lap.stop - lap.t)
        if clear then clears, best = clears + 1, min(best, lap.len or lap.stop - lap.t) end
    end
    local clear = clears == #laps
    local bits = { n == 1 and "1 boss" or n .. " bosses", H.Span(max(60, len)) }
    if (e.deaths or 0) > 0 then bits[3] = e.deaths == 1 and "1 fall" or e.deaths .. " falls" end
    if clears > 1 then bits[#bits + 1] = "best " .. H.Span(max(60, best)) end
    -- what the laps left, best first, each once, summed up at the end
    local sum = {}
    if brief then
        table.sort(haul, function(a, b) return a.sort > b.sort end)
        for _, d in ipairs(haul) do
            local old
            for _, o in ipairs(sum) do if o.id == d.id then old = o end end
            if old then old.many = (old.many or 1) + 1
            elseif #sum < 10 then
                local o = {}
                for q, x in pairs(d) do o[q] = x end
                sum[#sum + 1] = o
            end
        end
    end
    if e.again then bits[#bits + 1] = "run " .. nth + 1 end
    return { way = way, run = e.again and nth + 1 or nil, plainRun = e.again and nth + 1 >= QUICK, laps = #laps, haul = #sum > 0 and sum or nil, place = place, seg = seg, vis = vis, kills = kills, n = n, last = kills[n].a, done = v, k = k,
        L = v + BACK + (e.pace == "brief" and #sum == 0 and 0.8 or READ + (#sum > 0 and 0.5 or 0)) + way.intro / OUT,
        shown = shown, pops = pops, lvls = lvls,
        title = (e.n or "A dungeon"):upper(), stop = (wing or e.n or "The dungeon"):upper() .. (#laps > 1 and "  x" .. #laps or clear and " CLEARED" or ""),
        sum = table.concat(bits, DOT), who = e.who or {} }
end

-- What the raid's own record adds to a visit's log: known = { [boss] = { first
-- (when you first killed it), dur, wipes (both only while it's sure they
-- belong to that kill) } }. Returns the classes of everyone who came.
local function Raid(rec, dg, name, t, log)
    local X, DL = rec.raids and rec.raids[dg], ns.DungeonLore
    if not X then return nil end
    log.known = {}
    for _, b in pairs(X.bosses or {}) do
        if (b.n or 0) > 0 and b.first then
            local n = DL and DL.CanonicalBoss and DL.CanonicalBoss(dg, name, b.name) or b.name
            local once = b.n == 1
            log.known[n] = { first = b.first, dur = once and b.best or nil, wipes = once and X.nights == 1 and (b.wipes or 0) or nil }
        end
    end
    local night = ns.Deeds.Night and ns.Deeds.Night(dg, t)
    if not (night and type(night.roster) == "string") then return nil end
    local who = {}
    for one, class in night.roster:gmatch("([^;,]+);(%a*)") do
        if one ~= ns.myName and one ~= ns.myFull and not ns.IsMe(one) then who[#who + 1] = class end
    end
    return who
end

-- What the run's own log kept of the run that began at t: your group's
-- classes, and { drops, pulls, best (your quickest kill of each boss before
-- it), fastest (it beat every clear before it), died }.
function I.Log(dg, t)
    local rec = ns.Deeds and ns.Deeds.Rec and ns.Deeds.Rec()
    local d = rec and rec.dg and rec.dg[dg]
    local DL = ns.DungeonLore
    local function Pulls(r) return ns.Deeds.Pulls and ns.Deeds.Pulls(r.pulls) or {} end
    local function Clear(r)
        for _, b in ipairs(r.bosses or {}) do if DL and DL.IsEnd and DL.IsEnd(dg, d.name, b) then return (r.len or 0) > 0 end end
    end
    local best, before = {}, 0
    -- in time order; a favorite campaign's runs are kept past the dungeon's last 10
    local runs = d and ns.Deeds.RunLog(dg) or {}
    for _, r in ipairs(runs) do
        if r.t == t then
            local who = {}
            for _, m in ipairs(r.party or {}) do
                if m.name ~= ns.myName and m.name ~= ns.myFull then
                    who[#who + 1] = ((m.class or "?"):upper():gsub(" ", ""))
                end
            end
            local log = { drops = r.drops, pulls = Pulls(r), best = best, died = {}, raid = d.raid }
            who = Raid(rec, dg, d.name, t, log) or who
            for _, l in ipairs(log.pulls) do l.name = DL and DL.CanonicalBoss and DL.CanonicalBoss(dg, d.name, l.name) or l.name end
            -- (a farm's run is no record, and none of them counts for one: Farm.lua)
            log.fastest = not r.farm and Clear(r) and not d.raid and before > 0
            for _, x in ipairs(log.fastest and runs or {}) do
                if x.t < t and not x.farm and Clear(x) and x.len <= r.len then log.fastest = false end
            end
            local Life = ns.Life
            for i = 1, Life and Life.Runs and Life.Runs() or 0 do
                local x = Life.Run(i)
                if x and x.t == t and x.dg == dg then for _, o in ipairs(x.died) do log.died[#log.died + 1] = o.at end end
            end
            return who, log
        end
        for _, l in ipairs(not r.farm and Pulls(r) or {}) do
            local name = DL and DL.CanonicalBoss and DL.CanonicalBoss(dg, d.name, l.name) or l.name
            if l.kill and (l.dur or 0) > 0 then best[name] = min(best[name] or 1e9, l.dur) end
        end
        if Clear(r) and not r.farm then before = before + 1 end
    end
end

-- Where you are at v: x, y, which way you face, and whether you're between
-- two parts of the same floor.
local function You(p, v)
    local c
    for _, s in ipairs(p.seg) do
        if s.a > v then break end
        c = s
    end
    if not c then return Along(p.seg[1].p, 0) end
    local f = C01((v - c.a) / max(1e-6, c.d))
    if c.t == "go" then return Along(c.p, Stride(f)) end
    if c.t == "kill" or c.t == "wipe" or c.t == "lvl" then return Along(c.p, 1) end
    if c.from ~= c.f then return Along(c.p, 0) end
    local q, s0 = Ease(f), c.p[1]
    return Mix(c.x, s0[1], q), Mix(c.y, s0[2], q), atan2(s0[2] - c.y, s0[1] - c.x), nil, true
end
I.You = You

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local V = { warm = {} }
I.V = V

-- A frame that fills its parent, with everything a floor needs to draw.
local function Canvas(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(lv)
    local c = { f = f }
    c.case = Pool(f, "line", "BACKGROUND", 0)
    c.ink = Pool(f, "line", "BACKGROUND", 1)
    c.band = Pool(f, "tex", "BACKGROUND", 2)
    c.dots = Pool(f, "tex", "BORDER", 0)
    c.me = Pool(f, "tex", "BORDER", 2)
    c.glow = Pool(f, "tex", "ARTWORK", -2, "ADD")
    c.back = Pool(f, "tex", "ARTWORK", 0)
    c.face = Pool(f, "face")
    c.face.make = function(on)
        local t = on:CreateTexture(nil, "ARTWORK", nil, 1)
        t.round = on:CreateMaskTexture()
        t.round:SetTexture(C.TEX_STEP, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        t:AddMaskTexture(t.round)
        return t
    end
    c.rim = Pool(f, "tex", "ARTWORK", 2)
    c.plate = Pool(f, "tex", "ARTWORK", 4)
    c.item = Pool(f, "tex", "ARTWORK", 5)
    c.top = Pool(f, "tex", "OVERLAY", 0, "ADD")
    c.wf = CreateFrame("Frame", nil, f)
    c.wf:SetAllPoints(f)
    c.wf:SetFrameLevel(lv + 1)
    c.words = Pool(c.wf, "word")
    c.words.make = H.NewWord
    c.all = { c.case, c.ink, c.band, c.dots, c.me, c.glow, c.back, c.face, c.rim, c.plate, c.item, c.top, c.words }
    return c
end

-- A floor: its map in twelve pieces, and a canvas over it.
local function View(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(lv)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.45, 0.34, 0.17, 1) -- parchment, so no dark line between two pieces
    local sheet = CreateFrame("Frame", nil, f)
    sheet:SetSize(W, MAPH)
    sheet:SetFrameLevel(lv + 1)
    local tiles = {}
    for i = 1, 12 do
        tiles[i] = D.Tile(sheet, nil, (i - 1) % 4, floor((i - 1) / 4), 256, 256, W, MAPH)
    end
    local c = Canvas(f, lv + 2)
    c.root, c.sheet, c.tiles = f, sheet, tiles
    f:Hide()
    return c
end

-- The painting in its brass frame, and the dark behind it.
local RIMS = { { 11, 0.086, 0.051, 0.024 }, { 8.5, 0.478, 0.353, 0.157 }, { 5.5, 0.851, 0.678, 0.333 }, { 2.5, 0.478, 0.353, 0.157 } }
local PW, PH, PY = 790, 486, 300
local function Scene(parent, lv)
    local dim = parent:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints(parent)
    dim:SetColorTexture(0.04, 0.024, 0.012, 1)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(lv)
    for i, r in ipairs(RIMS) do
        local t = f:CreateTexture(nil, "BACKGROUND", nil, i)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", -r[1], r[1])
        t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", r[1], -r[1])
        t:SetColorTexture(r[2], r[3], r[4], 1)
    end
    local pic = f:CreateTexture(nil, "BORDER")
    pic:SetAllPoints(f)
    f:Hide()
    return { f = f, pic = pic, dim = dim, glow = Pool(f, "tex", "ARTWORK", 0, "ADD") }
end

-- stage: the replay's; L: the level its first frame takes (it uses twelve).
function I.Build(stage, L)
    V.stage = stage
    V.root = CreateFrame("Frame", nil, stage)
    V.root:SetAllPoints(stage)
    V.root:SetFrameLevel(L)
    V.box = CreateFrame("Frame", nil, V.root)
    V.box:SetFrameLevel(L + 1)
    if V.box.SetClipsChildren then V.box:SetClipsChildren(true) end
    V.now, V.next = View(V.box, L + 2), View(V.box, L + 6)
    V.scene = Scene(V.root, L + 10)
    V.over = Canvas(V.root, L + 10)
    V.root:Hide()
end

-- A floor the client has no map of: clean parchment, the place's dark wall,
-- and the game's top-down pictures of it, warmed, lifted and cut to its shape.
local function Ground(c, own)
    local g, s = c.ground, c.sheet
    if not g then
        if not own then return end
        g = { page = {}, pics = {}, lift = {}, all = {} }
        c.ground = g
        local function Mask()
            local m = D.NoSnap(s:CreateMaskTexture())
            m:SetAllPoints(s)
            return m
        end
        function g.New(layer, sub, mask, blend)
            local t = D.NoSnap(s:CreateTexture(nil, layer, nil, sub))
            t:AddMaskTexture(mask)
            if blend then t:SetBlendMode(blend) end
            g.all[#g.all + 1] = t
            return t
        end
        g.inner, g.shape = Mask(), Mask()
        g.inner:SetTexture(ART .. "floor-page", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        for i = 0, 3 do
            local t = g.New("BORDER", 0, g.inner)
            local x, y = i % 2 * 512, floor(i / 2) * 512
            local w, h = min(512, W - x), min(512, MAPH - y)
            t:SetTexture("Interface\\AdventureMap\\AdventureMapParchmentTile", nil, nil, "TRILINEAR")
            t:SetTexCoord(0, w / 512, 0, h / 512)
            t:SetSize(w, h)
            t:SetPoint("TOPLEFT", s, "TOPLEFT", x, -y)
        end
        g.wall = D.NoSnap(s:CreateTexture(nil, "BORDER", nil, 1))
        g.wall:SetAllPoints(s)
        g.wall:SetVertexColor(0.24, 0.14, 0.06, 0.88)
        g.all[#g.all + 1] = g.wall
        g.tint = g.New("ARTWORK", 2, g.shape)
        g.tint:SetAllPoints(s)
        g.tint:SetColorTexture(0.86, 0.66, 0.36, 0.12)
    end
    for _, t in ipairs(g.all) do t:SetShown(own ~= nil) end
    if not own then return end
    g.shape:SetTexture(ART .. "floor-" .. own.art, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    g.wall:SetTexture(ART .. "floor-" .. own.art .. "-wall")
    for i = 1, max(#own.tiles / 3, #g.pics) do
        local file, x, y = own.tiles[i * 3 - 2], own.tiles[i * 3 - 1], own.tiles[i * 3]
        if not g.pics[i] then
            g.pics[i], g.lift[i] = g.New("ARTWORK", 0, g.shape), g.New("ARTWORK", 1, g.shape, "ADD")
        end
        for _, t in ipairs({ g.pics[i], g.lift[i] }) do
            t:SetShown(file ~= nil)
            if file then
                t:SetTexture(file, nil, nil, "TRILINEAR")
                t:SetDesaturation(0.4)
                t:SetVertexColor(1, 0.86, 0.64, t == g.lift[i] and 0.8 or 1)
                t:SetSize(own.size, own.size)
                t:ClearAllPoints()
                t:SetPoint("TOPLEFT", s, "TOPLEFT", x, -y)
            end
        end
    end
end

local function SetFloor(c, place, f)
    if c.place == place and c.floor == f then return end
    c.place, c.floor = place, f
    Ground(c, place.own)
    if place.free and not c.paint then
        c.paint = D.NoSnap(c.sheet:CreateTexture(nil, "ARTWORK", nil, 3))
        c.paint:SetAllPoints(c.sheet)
    end
    if c.paint then c.paint:SetShown(place.free ~= nil) end
    if place.free then
        local s = place.scene
        c.paint:SetTexture(Places.Painting(place), nil, nil, "TRILINEAR")
        c.paint:SetTexCoord(s.l / s.w, s.r / s.w, s.t / s.h, s.b / s.h)
        c.paint:SetVertexColor(0.86, 0.84, 0.82)
        return
    end
    for i, t in ipairs(c.tiles) do t:SetTexture(Places.Tile(place, f, i), nil, nil, "TRILINEAR") end
end

---------------------------------------------------------------------------
-- Drawing kit
---------------------------------------------------------------------------

local function Put(pool, file, x, y, w, h, r, g, b, a, rot)
    if a <= 0.004 then return end
    local t = Take(pool)
    t:SetTexture(file)
    t:SetVertexColor(r, g, b, C01(a))
    t:SetRotation(rot or 0)
    Box(t, pool.f, x, y, w, h)
    return t
end

local function Square(pool, x, y, s, r, g, b, a)
    local t = Take(pool)
    t:SetColorTexture(r, g, b, C01(a))
    t:SetVertexColor(1, 1, 1, 1)
    Box(t, pool.f, x, y, s, s)
end

local function Say(c, text, x, y, size, color, a, k)
    local on, pool = H.V.on, H.V.pool
    H.V.on, H.V.pool = c.wf, c.words
    H.Say(text, x, y + size * 0.34, size, color, a, k, "c", nil, "THICKOUTLINE")
    H.V.on, H.V.pool = on, pool
end

-- A creature's face, drawn by the game from its look; false when it can't.
local function Portrait(t, look)
    if t.look == look then return true end
    t.look = nil
    if not SetPortraitTextureFromCreatureDisplayID or not pcall(SetPortraitTextureFromCreatureDisplayID, t, look) then
        return false
    end
    t.look = look
    return true
end

-- The first drawing of a look loads its model, which takes a moment: they're
-- all drawn once, unseen, while the painting is up.
local function Warm(p)
    if V.warmed == p then return end
    V.warmed = p
    local n = 0
    for _, k in ipairs(p.kills) do
        if type(k.face) == "number" then
            n = n + 1
            local t = V.warm[n] or V.root:CreateTexture(nil, "BACKGROUND")
            V.warm[n] = t
            t:SetSize(1, 1)
            t:SetPoint("TOPLEFT", V.root, "TOPLEFT", 0, 0)
            t:SetAlpha(0)
            Portrait(t, k.face)
        end
    end
end

-- A boss's portrait in a round gold rim. r: half its width; dead: 0 to 1.
local function Medal(c, kill, x, y, r, dead, a)
    a = C01(a)
    if a <= 0.004 then return end
    local s = r * 2.25
    local lit = 1 - 0.2 * dead
    Put(c.back, ART .. "medal", x, y, s, s, lit, lit, lit, a):SetTexCoord(0, 0.5, 0, 1)
    local t = Take(c.face)
    local look = type(kill.face) == "number"
    if look and Portrait(t, kill.face) then
        t:SetTexCoord(0, 1, 0, 1)
        Box(t, c.face.f, x, y, s * 0.85, s * 0.85)
    elseif kill.face and not look then
        t.look = nil
        t:SetTexture(kill.face)
        -- the middle of the portrait (128 x 64), its shoulders past the rim
        t:SetTexCoord(0.156, 0.742, 0, 1)
        Box(t, c.face.f, x, y + s * 0.069, s * 1.1, s * 0.9375)
    else
        t.look = nil
        t:SetTexture(SKULL)
        t:SetTexCoord(0, 1, 0, 1)
        Box(t, c.face.f, x, y, s * 0.525, s * 0.525)
    end
    Box(t.round, c.face.f, x, y, s * 0.85, s * 0.85)
    if t.SetDesaturation then t:SetDesaturation(0.8 * dead) else t:SetDesaturated(dead > 0.5) end
    t:SetVertexColor(lit, lit, lit, a)
    Put(c.rim, ART .. "medal", x, y, s, s, lit, lit, lit, a):SetTexCoord(0.5, 1, 0, 1)
end

local function Ring(c, x, y, r, col, a)
    Put(c.glow, ART .. "ring", x, y, r * 2, r * 2, col[1], col[2], col[3], a)
end
local function Glow(c, x, y, r, col, a)
    Put(c.glow, C.TEX_DOT, x, y, r * 2, r * 2, col[1], col[2], col[3], a)
end

-- the ding, here: ReplayDraw.lua's own, on this floor
local function Ding(c, x, y, a, fx)
    D.Ding(function(tex, px, py, w, h, r, g, b, al, turn) Put(c.glow, tex, px, py, w, h, r, g, b, al, turn) end,
        function(px, py, ra, reach, col)
            if ra > 0 and ra < 0.58 then Ring(c, px, py, 5 + reach * (1 - exp(-ra * 7)), { D.Hex(col) }, 1 - ra / 0.58) end
        end, x, y, a, fx)
end

local function Slash(c, x, y, l, rot, a)
    if a < 0 or a > 0.34 then return end
    local s, f = Out(a / 0.09), 1 - Ease((a - 0.1) / 0.24)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.085 * (1 + f * 0.4), 1, 0.94, 0.8, f, -rot)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.05, 1, 1, 1, f, -rot)
end

-- What a boss's death sets loose, each place its own (ReplayPlaces.lua, fx):
-- drawn round x, y, a seconds after the kill, k its size, seed its own chance.
local FX = {}
-- souls rising
function FX.soul(c, x, y, a, k, col, seed)
    for i = 0, 2 do
        local t = a - 0.05 - i * 0.07
        if t > 0 then
            local px = x + sin(t * 5 + i * 2.1 + seed) * 11 * k + (i - 1) * 9 * k
            local py = y - 10 * k - t * (80 + i * 18) * k
            local f = (1 - Ease(t / 1.05)) * 0.8
            for j = 0, 4 do
                Glow(c, px - sin(t * 5 - j * 0.35 + i * 2.1 + seed) * 1.5 * k * j, py + j * 7 * k,
                    (9 - j * 1.3) * k, col, f * (1 - j * 0.18))
            end
        end
    end
end
-- a bell's rings
local BELL = { 1, 0.75, 0.43 }
function FX.bell(c, x, y, a, k)
    for i = 0, 2 do
        local t = a - i * 0.16
        if t > 0 then Ring(c, x, y, (20 + 150 * Out(t / 0.9)) * k, BELL, 0.5 * (1 - Ease(t / 0.8)) * (1 - i * 0.22)) end
    end
end
-- sparks thrown up, falling back
local SPARK = { 1, 0.86, 0.55 }
function FX.ember(c, x, y, a, k, col, seed)
    for i = 1, 16 do
        local r, s, u = Rnd(seed * 31 + i), Rnd(seed * 31 + i + 40), Rnd(seed * 31 + i + 80)
        local life = 0.7 + 0.55 * u
        if a < life then
            local px, py = x + (r - 0.5) * 230 * a * k, y - ((90 + 150 * s) * a - 170 * a * a) * k
            local f = 1 - Ease(a / life)
            Glow(c, px, py, (4 + 5 * u) * k, col, 0.9 * f)
            Glow(c, px, py, 2.4 * k, SPARK, f)
        end
    end
end
-- spores drifting off in a slow turn
function FX.spore(c, x, y, a, k, col, seed)
    for i = 1, 14 do
        local r, s = Rnd(seed * 17 + i), Rnd(seed * 17 + i + 40)
        local w = r * 6.283 + a * (0.6 + s)
        local d = (18 + (45 + 60 * s) * Out(a / 1.3)) * k
        Glow(c, x + cos(w) * d, y + sin(w) * d * 0.8 - 26 * a * k, (3 + 5 * s) * k, col,
            0.85 * Ease(a * 7) * (1 - Ease((a - 0.4 - 0.3 * r) / 0.6)) * (0.7 + 0.3 * sin(a * 9 + i)))
    end
end
-- bubbles, wobbling up
function FX.bubble(c, x, y, a, k, col, seed)
    for i = 1, 11 do
        local r, s = Rnd(seed * 23 + i), Rnd(seed * 23 + i + 40)
        local t = a - r * 0.3
        if t > 0 then
            local px = x + ((s - 0.5) * 84 + sin(t * 7 + i) * 5) * k
            local py = y + 16 * k - t * (70 + 70 * s) * k
            local f = Ease(t * 8) * (1 - Ease((t - 0.45) / 0.45))
            Ring(c, px, py, (5 + 7 * r) * k * (1 + 0.3 * t), col, 0.9 * f)
            Glow(c, px - 2 * k, py - 2 * k, 2.6 * k, col, 0.8 * f)
        end
    end
end
-- a stroke of light from one point to another
local function Stroke(c, x1, y1, x2, y2, h, col, a)
    local l = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
    Put(c.glow, ART .. "slash", (x1 + x2) / 2, (y1 + y2) / 2, l * 1.25, h, col[1], col[2], col[3], a, -atan2(y2 - y1, x2 - x1))
end
-- lightning, jumping six times
function FX.bolt(c, x, y, a, k, col, seed)
    local n = floor(a * 11)
    if n > 5 then return end
    local f = 1 - (a * 11 - n) * 0.7
    for i = 1, 4 do
        local w = (i + Rnd(seed * 13 + n * 7 + i) * 0.8) * 1.571
        local px, py = x + cos(w) * 22 * k, y + sin(w) * 22 * k
        for j = 1, 4 do
            local v = w + (Rnd(seed * 13 + n * 29 + i * 5 + j) - 0.5) * 1.9
            local d = (14 + 10 * Rnd(seed + n * 3 + i + j)) * k
            local qx, qy = px + cos(v) * d, py + sin(v) * d
            Stroke(c, px, py, qx, qy, 8 * k, col, f)
            Stroke(c, px, py, qx, qy, 3.5 * k, SPARK, f)
            px, py = qx, qy
        end
    end
end
-- dust rolling out along the ground
function FX.dust(c, x, y, a, k, col, seed)
    for i = 1, 12 do
        local r, s = Rnd(seed * 19 + i), Rnd(seed * 19 + i + 40)
        local w = (i + r * 0.7) * 0.5236
        local d = (20 + (70 + 40 * s) * Out(a / 1.1)) * k
        Glow(c, x + cos(w) * d, y + 8 * k + sin(w) * d * 0.62, (14 + 26 * Out(a)) * k, col,
            0.34 * Ease(a * 9) * (1 - Ease((a - 0.15) / 0.95)))
    end
end
-- thorns bursting out of the ground, and drawing back
function FX.thorn(c, x, y, a, k, col, seed)
    local g = Out(a / 0.22) * (1 - Ease((a - 0.55) / 0.6))
    if g <= 0.01 then return end
    for i = 1, 9 do
        local r, s = Rnd(seed * 29 + i), Rnd(seed * 29 + i + 40)
        local w = (i + r * 0.6) * 0.698
        local l = (34 + 40 * s) * g * k
        local x1, y1 = x + cos(w) * 24 * k, y + sin(w) * 24 * k
        Stroke(c, x1, y1, x1 + cos(w + (s - 0.5) * 0.5) * l, y1 + sin(w + (s - 0.5) * 0.5) * l, (9 + 4 * r) * k, col, 0.9 * g)
    end
end
-- a turning circle of runes
function FX.rune(c, x, y, a, k, col)
    local f = Ease(a * 6) * (1 - Ease((a - 0.65) / 0.6))
    local r = (58 + 14 * Out(a / 0.5)) * k
    Ring(c, x, y, r, col, 0.6 * f)
    Ring(c, x, y, r * 0.8, col, 0.35 * f)
    for i = 0, 7 do
        local w = i * 0.785 + a * 0.9
        local px, py = x + cos(w) * r * 0.9, y + sin(w) * r * 0.9
        -- each a little mark: a stem and a bar, no two neighbours alike
        local ux, uy = cos(w) * 7 * k, sin(w) * 7 * k
        Stroke(c, px - ux, py - uy, px + ux, py + uy, 4 * k, col, f)
        local b = i % 3 - 1
        local bx, by = px + ux * 0.6 * b, py + uy * 0.6 * b
        Stroke(c, bx - uy * 0.7, by + ux * 0.7, bx + uy * 0.7, by - ux * 0.7, 3.5 * k, col, f)
        Glow(c, px, py, 8 * k, col, 0.35 * f)
    end
end
I.FX = FX

-- A kill's light and ring, then the place's own.
local function Burst(c, place, x, y, a, k, seed)
    if a < 0 or a > 1.3 then return end
    local col = place.glow
    Ring(c, x, y, (16 + 74 * Out(a / 0.45)) * k, col, 0.8 * (1 - Ease(a / 0.5)))
    Glow(c, x, y, 62 * k * (1 + a), col, 0.75 * (1 - Ease(a / 0.4)))
    if type(place.fx) == "table" then
        for _, f in ipairs(place.fx) do FX[f](c, x, y, a, k, col, seed) end
    else
        FX[place.fx](c, x, y, a, k, col, seed)
    end
end

local function Crit(a, fx) return fx and 1 + 1.1 * exp(-a * 12) or 1 end

-- What a boss dropped springs out of them into a row under (or, low on the
-- map, over) them; the best of it is named, and who won it.
local function Drops(c, kill, x, y, a, al, fx, up, under, more)
    local list, sz = kill.loot, 46
    if #list == 0 or a < 0.38 or al <= 0 then return end
    local r = kill.last and 48 or 36
    local ry = up and y - r - 84 - more or y + r + (under and 82 + more or 38) -- under: their name is there
    local best = list[1]
    local wide = max(H.Width(best.n, 23), #list * (sz + 10), 170) + 90
    local mid = Clamp(x, wide / 2, W - wide / 2)
    -- dark behind it all, or blue and green names are lost on the parchment
    Put(c.plate, ART .. "band", mid, up and ry - 26 or ry + 28, wide, 142, 0.063, 0.039, 0.024, 0.86 * al * Ease((a - 0.38) * 7))
    for i, d in ipairs(list) do
        local ia = a - 0.38 - (i - 1) * 0.1
        if ia > 0 then
            local q = fx and Out(ia / 0.2) or 1
            local s = sz * (fx and 0.4 + 0.6 * q + 0.35 * exp(-ia * 12) * q or 1)
            local ix, iy = Mix(x, mid + (i - 1 - (#list - 1) / 2) * (sz + 10), q), Mix(y, ry, q)
            local cr, cg, cb = D.Hex(H.LootHex(d.q, d.link))
            Glow(c, ix, iy, s * 1.1, { cr, cg, cb }, al * (0.25 + (fx and 0.7 * exp(-ia * 4) or 0)))
            Square(c.plate, ix, iy, s + 9, 0.07, 0.04, 0.02, al)
            Square(c.plate, ix, iy, s + 5, cr, cg, cb, al)
            local t = Put(c.item, H.Icon(d), ix, iy, s, s, 1, 1, 1, al)
            if t then t:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
        end
    end
    local d, ta = best, a - 0.5
    if ta > 0 then
        local ty = up and ry - 68 or ry + 45
        Say(c, d.n, mid, ty, 23, H.LootHex(d.q, d.link), al * Ease(ta * 8), fx and 1 + 0.6 * exp(-ta * 12) or 1)
        local cc = not d.me and RAID_CLASS_COLORS and RAID_CLASS_COLORS[d.class or ""]
        local how = d.roll and (DOT .. (d.how == "greed" and "Greed " or "Need ") .. d.roll) or ""
        if d.me or d.who then
            Say(c, (d.me and "Yours" or d.who) .. how, mid, ty + 24, 17,
                d.me and GOLD or cc and ("#%02x%02x%02x"):format(cc.r * 255, cc.g * 255, cc.b * 255) or CREAM, al * Ease(ta * 8))
        end
    end
end

---------------------------------------------------------------------------
-- A floor at v
---------------------------------------------------------------------------

-- which lap it is at v
local function LapAt(p, v)
    local n = 1
    for _, s in ipairs(p.seg) do
        if s.a > v then break end
        n = s.lap or 1
    end
    return n
end

local function Trail(c, p, v, f, X, Y, z)
    local lap = LapAt(p, v)
    local w = 4.2 * z / max(1, z * 0.8)
    for _, s in ipairs(p.seg) do
        if s.a > v then break end
        if s.t == "go" and s.f == f and #s.p > 1 and (s.lap or 1) == lap then
            local ex, ey, _, n = Along(s.p, Stride(C01((v - s.a) / max(1e-6, s.d))))
            for i = 2, n do
                local a, b = s.p[i - 1], s.p[i]
                local x1, y1 = X + a[1] * z, Y + a[2] * z
                local x2, y2 = X + (i == n and ex or b[1]) * z, Y + (i == n and ey or b[2]) * z
                for q = 1, 2 do
                    local l = Take(q == 1 and c.case or c.ink)
                    l:SetStartPoint("TOPLEFT", c.f, x1, -y1)
                    l:SetEndPoint("TOPLEFT", c.f, x2, -y2)
                    l:SetThickness(q == 1 and w + 3 or w)
                    if q == 1 then l:SetColorTexture(0.165, 0.051, 0.024, 1) else l:SetColorTexture(0.824, 0.212, 0.118, 1) end
                end
            end
        end
    end
end

-- The wide shot for a stay on a floor: as close as shows every room you go
-- to there, clear of the bar.
local function Shot(l, SH)
    local b, top, foot = l.box, 96, 126
    local z = Clamp(min((W - 240) / max(1, b[3] - b[1]), (SH - top - foot) / max(1, b[4] - b[2])), 1, 1.6)
    local X = Clamp(W / 2 - (b[1] + b[3]) / 2 * z, W - W * z, 0)
    local Y = Clamp((SH + top - foot) / 2 - (b[2] + b[4]) / 2 * z, SH - 46 - MAPH * z, 0)
    return z, X, Y
end
I.Shot = Shot

-- The camera at v: the wide shot, leaning towards the room you're heading
-- for. Between a chase, which Joe found jarring, and the wide shot held
-- still, which he found too static (2026-12-22). It follows rooms, never the
-- arrow: one soft move for each walk, spread over SPAN seconds so it leaves
-- before you do and is still settling as the boss falls, and a little closer
-- while you stand over them.
local CAM = { lean = 0.6, zoom = 0.5, push = 0.07, span = 1.5 }
I.CAM = CAM
-- how much of the span around v is over by the time t, 0 to 1, soft at both ends
local function Before(t, v)
    local u = C01((t - v) / CAM.span + 0.5)
    return u - sin(u * 6.28318) / 6.28318
end
local function Camera(l, v, SH)
    local z0, X0, Y0 = Shot(l, SH)
    local fx, fy, on = 0, 0, 0
    for i, q in ipairs(l.look) do
        local w = (l.look[i + 1] and Before(l.look[i + 1][1], v) or 1) - Before(q[1], v)
        fx, fy = fx + q[2] * w, fy + q[3] * w
    end
    for _, q in ipairs(l.near) do on = on + Before(q[2], v) - Before(q[1] - 0.2, v) end
    local z = Mix(z0, max(1.6, z0 * 1.2), CAM.zoom) * (1 + CAM.push * on)
    local mid = (SH - 46) / 2 + 20 -- the middle of what the bar leaves
    local x, y = Mix((W / 2 - X0) / z0, fx, CAM.lean), Mix((mid - Y0) / z0, fy, CAM.lean)
    return z, Clamp(W / 2 - x * z, W - W * z, 0), Clamp(mid - y * z, SH - 46 - MAPH * z, 0)
end
I.Camera = Camera

local function DrawFloor(c, p, v, vis, SH, alpha, fx)
    SetFloor(c, p.place, vis.f)
    c.root:ClearAllPoints()
    c.root:SetPoint("TOPLEFT", V.box, "TOPLEFT", 0, 0)
    c.root:SetSize(W, SH)
    c.root:SetAlpha(alpha)
    c.root:Show()
    local n = p.n
    local t0 = vis.a + vis.d * 0.98
    local t1 = max(t0, min(vis.z - 1e-3, p.done))
    local z, X, Y = Camera(vis, v, SH)
    -- once it's over, back to see the whole floor
    local far = Ease((v - p.done) / BACK)
    z, X, Y = Mix(z, 1, far), Mix(X, 0, far), Mix(Y, 0, far)
    c.sheet:SetScale(z)
    c.sheet:ClearAllPoints()
    c.sheet:SetPoint("TOPLEFT", c.root, "TOPLEFT", X / z, -Y / z)
    Trail(c, p, v, vis.f, X, Y, z)
    -- your group behind you, then you
    for i = #p.who, 1, -1 do
        local lag = (0.04 + 0.035 * (i % 7) + 0.0192 * i) * max(0.8, p.k)
        local x, y, _, _, fly = You(p, Clamp(v - lag, t0, t1))
        local al = fly and 0.35 or 1
        local an, rr = Rnd(i * 3) * 6.283, (7 + Rnd(i) * 7) * 1.5
        x, y = X + x * z + cos(an) * rr, Y + y * z + sin(an) * rr
        local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.who[i]]
        Put(c.dots, C.TEX_STEP, x, y, 10.8, 10.8, 0.07, 0.04, 0.02, al)
        Put(c.dots, C.TEX_STEP, x, y, 7.8, 7.8, cc and cc.r or 0.8, cc and cc.g or 0.8, cc and cc.b or 0.8, al)
    end
    local gone = p.kills[n].last and p.last + 0.25 or p.done
    if v < gone then
        local x, y, r, _, fly = You(p, Clamp(v, t0, t1))
        Put(c.me, ART .. "arrow", X + x * z, Y + y * z, 38, 38, 1, 1, 1, fly and 0.35 or 1, -r)
    end
    -- wipes, deaths and levels, as crit text where they happened
    for _, q in ipairs(p.pops) do
        if q.a > v then break end
        if q.f == vis.f then
            local a, x, y = v - q.a, X + q.x * z, Y + q.y * z
            local al = 1 - Ease((a - q.hold + 0.2) / 0.2)
            if q.skull then Put(c.rim, SKULL, x, y, 20, 20, 1, 0.75, 0.7, 0.85 * Ease(a * 8)) end
            if q.ding then
                -- the light goes up from you, its words at your feet (or over
                -- your head, low on the map)
                Ding(c, x, y, a, fx)
                local half = H.Width(q.text, 34) / 2 + 12
                local ty = y + 46 > SH - 46 - 24 and y - 52 or y + 46 - (fx and 8 * Ease(a * 2) or 8)
                Say(c, q.text, Clamp(x, (ty < 195 and 216 or 0) + half, W - half), ty, 34, GOLD, al, fx and 1 + 1.3 * exp(-a * 11) or 1)
            elseif al > 0 then
                local text, size, hit = q.text, q.size, a
                if q.wipe then
                    local m = min(q.wipe, 1 + floor(max(0, a - 0.2) / 0.28))
                    if a < 0.2 then m = 1 end
                    text, size, hit = m > 1 and "WIPE  x" .. m or "WIPE", 46, m > 1 and a - 0.2 - (m - 1) * 0.28 or a
                    if fx then
                        Ring(c, x, y, 20 + 90 * Out(a / 0.5), { 1, 0.2, 0.12 }, 0.8 * (1 - Ease(a / 0.55)))
                        Glow(c, x, y, 80, { 1, 0.15, 0.08 }, 0.7 * (1 - Ease(a / 0.5)))
                    end
                end
                local half = H.Width(text, size) / 2 + 12
                local ny = y > 90 and y - 34 or y + 48
                local left = ny < 195 and 216 or 0
                local nx = Clamp(x, left + half, W - half)
                Say(c, text, nx, ny, size, q.col or RED, al, min(Crit(max(0, hit), fx), min(nx - left, W - nx) / half))
                if q.sub then Say(c, q.sub, nx, ny + 40, 19, CREAM, al * Ease((a - 0.15) * 8)) end
            end
        end
    end
    -- the fallen stay in their rooms
    local lap = LapAt(p, v)
    for i, k in ipairs(p.kills) do
        if k.a > v then break end
        if k.f == vis.f and (k.lap or 1) == lap then
            local a, x, y = v - k.a, X + k.x * z, Y + k.y * z
            local big, small = k.last and 48 or n < 4 and 38 or 33, k.last and 28 or n < 4 and 24 or 20
            local set = Ease((a - k.hold) / 0.3) -- the pause over, they stay behind
            local lit = fx and not k.plain
            if k.lvl then Ding(c, x, y, a - 0.2, fx) end
            if lit then Burst(c, p.place, x, y, a, k.last and 1.875 or 1.25, i) end
            Medal(c, k, x, y, Mix(big, small, set) * (1 + 0.2 * far) * (lit and 1 + 0.7 * exp(-a * 16) or 1), k.last and 0 or set, 1)
            if lit then
                Slash(c, x, y, k.last and 250 or 160, -0.62 + ((i - 1) % 2) * 1.15, a)
                if k.last then Slash(c, x, y, 250, 0.6, a - 0.1) end
            end
            local al = k.plain and 0 or 1 - Ease((a - k.hold + 0.18) / 0.16) -- gone before you leave
            if al > 0 then
                local late = a - (k.late or 0) -- what waits for the dice
                if k.dice then
                    local ra = a - k.diceAt
                    al = al * (1 - Ease(ra / 0.2) * Ease((k.dice.L - ra) / 0.2)) -- they have the stage
                end
                local up = k.last and 78 or 56
                local ny = y - up
                -- which side everything goes is settled once, by where the
                -- camera has them halfway: it drifts, and nothing may jump
                local hz, hx, hy = Camera(vis, k.a + k.hold / 2, SH)
                hx, hy = hx + k.x * hz, hy + k.y * hz
                local under = hy - up < (k.says and 98 or 26)
                if under then ny = y + up end
                local size = k.last and 34 or 25
                local half = H.Width(k.up, size) / 2 + 12
                local left = ny < 195 and 216 or 0 -- clear of the running count
                local nx = Clamp(x, left + half, W - half)
                Say(c, k.up, nx, ny, size, k.last and LAST or GOLD, al,
                    min(Crit(a, fx), min(nx - left, W - nx) / half)) -- never past the edge as it lands
                -- beside them how long they took; over their name what made it special
                local ta = a - 0.14
                if k.when and ta > 0 then
                    local half2 = H.Width(k.when, 21) / 2
                    local side = hx + big + 12 + 2 * half2 < W - 14 and 1 or -1
                    Say(c, k.when, x + side * (big + 12 + half2), y, 21, CREAM, al, Crit(ta, fx))
                end
                local more = k.says and 6 + 34 * min(2, #k.says) or k.tag and 40 or 0
                ta = late - 0.26
                for j, one in ipairs(k.says or {}) do
                    local sa = ta - (j - 1) * STEP
                    if sa > 0 then
                        -- how far the ones after it have pushed it
                        local push = 0
                        for q = j + 1, #k.says do push = push + Ease((ta - (q - 1) * STEP) / 0.18) end
                        local ty = ny + (under and 38 + 34 * push or -(size + 13) - 34 * push)
                        local h3 = H.Width(one[1], 27) / 2 + 12
                        local l3 = ty < 195 and 216 or 0
                        local tx = Clamp(x, l3 + h3, W - h3)
                        Say(c, one[1], tx, ty, 27 - 3 * min(1, push), one[2], al * (1 - C01(push - 1)),
                            min(Crit(sa, fx), min(tx - l3, W - tx) / h3))
                    end
                end
                if k.tag and not k.says and ta > 0 then
                    local ty = ny + (under and 38 or -(size + 13))
                    if ty < 18 then ty = ny + 38 end
                    local h3 = H.Width(k.tag, 27) / 2 + 12
                    local l3 = ty < 195 and 216 or 0
                    local tx = Clamp(x, l3 + h3, W - h3)
                    Say(c, k.tag, tx, ty, 27, k.tcol, al, min(Crit(ta, fx), min(tx - l3, W - tx) / h3))
                end
                -- (a level's light first, then what dropped)
                Drops(c, k, x, y, late - (k.lvl and not k.dice and DINGED or 0), al, fx, hy + 185 > SH - 46, under, more)
            end
        end
    end
end

---------------------------------------------------------------------------
-- A tick
---------------------------------------------------------------------------

local function Clean()
    for _, c in ipairs({ V.now, V.next, V.over }) do
        for _, pool in ipairs(c.all) do Done(pool) end
    end
end

local function Fold(f, s, a, x, y, w, h)
    f:SetScale(s)
    f:SetSize(w, h)
    f:ClearAllPoints()
    f:SetPoint("CENTER", V.stage, "TOPLEFT", x / s, -y / s)
    f:SetAlpha(a)
end

-- Run e at v seconds from its door, which is at dx, dy on the stage.
function I.Draw(e, v, dx, dy, SH, fx)
    local p = e.trip
    V.root:Show()
    Warm(p)
    -- the painting opens out of the door, then grows into the map; and at the
    -- end the same, backwards
    local sc, pic = p.place.scene, V.scene
    local way = p.way
    local OPEN, TURN = way.open, way.turn
    local m = v < way.intro and v or max(0, p.L - v) * OUT -- seconds from the nearer door
    local o, q = Out(m / OPEN), Ease((m - TURN) / 0.5)
    local pw, ph = Mix(PW * Mix(0.02, 1, o), W, q), Mix(PH * Mix(0.35, 1, Out(o * 1.6)), SH, q)
    local pa = C01(o * 3) * (1 - Ease((q - 0.3) / 0.7))
    pic.dim:SetAlpha(0.5 * o * (1 - q))
    pic.f:SetShown(pa > 0.004)
    if pa > 0.004 then
        local px, py = Mix(Mix(dx, W / 2, o), W / 2, q), Mix(Mix(dy, PY, o), SH / 2, q)
        pic.f:SetSize(pw, ph)
        pic.f:ClearAllPoints()
        pic.f:SetPoint("CENTER", V.root, "TOPLEFT", px, -py)
        pic.f:SetAlpha(pa)
        -- as much of the picture as the frame shows, drawing slowly nearer
        local near = 1.02 + 0.05 * m + 0.25 * q
        local kx = PW * near / (sc.r - sc.l) -- stage units to one of the picture's
        local cu, cv, hu, hv = (sc.l + sc.r) / 2, (sc.t + sc.b) / 2, pw / 2 / kx, ph / 2 / kx
        hu, hv = min(hu, (sc.r - sc.l) / 2), min(hv, (sc.b - sc.t) / 2)
        pic.pic:SetTexture(Places.Painting(p.place))
        local fw, fh = sc.w or 512, sc.h or 512
        pic.pic:SetTexCoord((cu - hu) / fw, (cu + hu) / fw, (cv - hv) / fh, (cv + hv) / fh)
        local gx, gy = pw / 2 / hu, ph / 2 / hv
        for i = 1, #sc.fires, 3 do
            local x, y = (sc.fires[i] - cu) * gx, (sc.fires[i + 1] - cv) * gy
            if abs(x) < pw / 2 - 20 and abs(y) < ph / 2 - 20 then
                local fl = 0.5 + sc.flicker * (0.25 * sin(v * 7.3 + i) + 0.2 * sin(v * 17 + i * 2))
                Put(pic.glow, C.TEX_DOT, pw / 2 + x, ph / 2 + y, sc.fires[i + 2] * 2, sc.fires[i + 2] * 2,
                    sc.light[1], sc.light[2], sc.light[3], 0.6 * fl)
            end
        end
    end
    Done(pic.glow)
    -- the map: over the painting's place as that fades
    local s, a, my = 1, 1, SH / 2
    if m < way.intro then s, a, my = pw / W, Ease(q / 0.35), Mix(PY, SH / 2, q) end
    Fold(V.box, s, a, W / 2, my, W, SH)
    local i = 1
    while p.vis[i + 1] and v >= p.vis[i + 1].a do i = i + 1 end
    local c = p.vis[i]
    if c.from and v < c.a + c.d then
        -- another floor: one still fades into the next
        DrawFloor(V.now, p, c.a - 1e-3, p.vis[i - 1], SH, 1, fx)
        DrawFloor(V.next, p, v, c, SH, Ease((v - c.a) / c.d), fx)
    else
        DrawFloor(V.now, p, v, c, SH, 1, fx)
        V.next.root:Hide()
        if p.vis[i + 1] then SetFloor(V.next, p.place, p.vis[i + 1].f) end -- ready before it's needed
    end
    -- the name as you go in; how it ended, once it has
    local low = SH - 46
    o = V.over
    local g, ta = p.place.glow, v - min(0.28, OPEN * 0.6)
    if ta > 0 and v < way.intro then
        local pale = ("#%02x%02x%02x"):format(floor(255 * Mix(g[1], 1, 0.35)), floor(255 * Mix(g[2], 1, 0.35)),
            floor(255 * Mix(g[3], 1, 0.35)))
        -- a long name is set smaller, to stay clear of the counts in the corner
        Say(o, p.title, W / 2, PY - PH / 2 + 62, 40 * min(1, 500 / H.Width(p.title, 40)), pale, Ease(ta * 8) * (1 - Ease((v - TURN - 0.1) / 0.25)), Crit(ta, fx))
    end
    -- a drop you fought over: everyone's dice
    for _, k in ipairs(p.kills) do
        local ra = k.dice and v - k.a - k.diceAt
        if ra and ra >= 0 and ra < k.dice.L then
            Square(o.band, W / 2, SH / 2, W * 1.1, 0.04, 0.024, 0.012, 0.5 * Ease(ra / 0.2) * Ease((k.dice.L - ra) / 0.25))
            ns.ReplayDice.Draw(k.dice, ra, SH, fx)
        end
    end
    -- another lap: its number, big, as you go round again
    -- (on quick laps it stays up and counts, small and still)
    for _, s in ipairs(p.seg) do
        if s.again and v >= s.a and v < p.done then -- (its number)
            if s.quick then
                if LapAt(p, v) == s.lap then
                    Say(o, "RUN " .. s.again, W / 2, 96, 40, GOLD, 1 - Ease((v - p.done + 0.25) / 0.25), 1 + (fx and 0.25 * exp(-(v - s.a) * 12) or 0))
                end
            elseif v < s.z then
                Say(o, "RUN " .. s.again, W / 2, 150, 48, GOLD, 1 - Ease((v - s.z + 0.25) / 0.25), Crit(v - s.a, fx))
            end
        end
    end
    if p.run and v >= way.intro - 0.25 and v < p.done then
        local ra = v - way.intro + 0.25
        if p.plainRun then
            Say(o, "RUN " .. p.run, W / 2, 96, 40, GOLD, 1 - Ease((v - p.done + 0.25) / 0.25), 1 + (fx and 0.25 * exp(-ra * 12) or 0))
        elseif ra < 0.95 then
            Say(o, "RUN " .. p.run, W / 2, 150, 48, GOLD, 1 - Ease((ra - 0.7) / 0.25), Crit(ra, fx))
        end
    end
    local ea = v - p.done - 0.7
    if ea > 0 then
        local go = Ease((m - OPEN + 0.1) / 0.3) -- gone as the painting closes
        local many = p.n > 4 or p.haul
        Put(o.band, ART .. "band", W / 2, low - (many and 84 or 62), 980, many and 190 or 130, 0.063, 0.039, 0.024,
            Ease(ea * 8) * go * 0.92)
        if p.haul then
            for j, d in ipairs(p.haul) do
                local ia = ea - (j - 1) * 0.04
                if ia > 0 then
                    local x, y, al = W / 2 + (j - 1 - (#p.haul - 1) / 2) * 56, low - 128, go * Ease(ia * 10)
                    local s = 42 * (fx and 1 + 0.5 * exp(-ia * 14) or 1)
                    local cr, cg, cb = D.Hex(H.LootHex(d.q, d.link))
                    Glow(o, x, y, s * 1.1, { cr, cg, cb }, 0.3 * al)
                    Square(o.plate, x, y, s + 9, 0.07, 0.04, 0.02, al)
                    Square(o.plate, x, y, s + 5, cr, cg, cb, al)
                    local t = Put(o.item, H.Icon(d), x, y, s, s, 1, 1, 1, al)
                    if t then t:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
                    if d.many then Say(o, "x" .. d.many, x + 14, y + 16, 15, CREAM, al) end
                end
            end
        elseif many then
            local gap = min(56, 820 / p.n)
            for j, k in ipairs(p.kills) do
                local ka = ea - (j - 1) * 0.025
                if ka > 0 then
                    Medal(o, k, W / 2 + (j - 1 - (p.n - 1) / 2) * gap, low - 126,
                        gap * 0.44 * (fx and 1 + 0.5 * exp(-ka * 14) or 1), 0, go * Ease(ka * 10))
                end
            end
        end
        Say(o, p.stop, W / 2, low - 78, 38, GOLD, Ease(ea * 8) * go, Crit(ea, fx))
        Say(o, p.sum, W / 2, low - 44, 19, CREAM, Ease((ea - 0.12) * 6) * go)
    end
    Clean()
end

-- Is a run on show (its map covers the world's)?
function I.Shown() return V.root ~= nil and V.root:IsShown() end

function I.Hide()
    if not I.Shown() then return end
    Clean()
    V.now.root:Hide()
    V.next.root:Hide()
    V.root:Hide()
end
