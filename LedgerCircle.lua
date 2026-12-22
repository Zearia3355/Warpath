-- Warpath: LedgerCircle
-- The Ledger's figures for a circle (3.9.0, docs/design/allies.md, "Every
-- field the log carries is used on a page"): the guild's, your allies'
-- or both together, from the war log (Log.lua), in the shape Ledger.Stats
-- gives a character, so every spread draws a circle with its own code.
--
-- LedgerCircle.Data(view) -> s or nil; view "guild", "allies" or "all"
-- (guild + allies circle, each event once by identity). nil when the log
-- is off or the circle isn't open. Cached until a circle the view reads
-- changes; each originator's events are decoded once per change.
--
-- What the log carries, and where it goes: kills and deaths per player
-- (s.guild, the circle's own spread 7, and s.tally), maps (s.lands), times
-- (s.hours, s.weekdays, s.calendar; folds' hours are UTC and shown local,
-- as Ledger's LocalHour), victims' name, class, level, race and guild
-- (s.slain, s.foes.slain, s.who), killers of PvP deaths (s.slew,
-- s.foes.struck), multi-kill tiers (s.multi), feats (avenged), streaks
-- ended by a death (s.tally.best, s.streaks, the longest-streak record),
-- deaths to the wilds (s.wilds, with takers and spots), folds (kills,
-- deaths, best, maps, hours, classes, guilds, foes). Kills marked shared
-- count on the player's row and in their feats (tiers, avenged, the
-- hour's record), never in the circle's totals: another player's report
-- of that kill counts it. What the log doesn't carry (yards, sightings,
-- flights, corpse runs, screenshots, campaigns, the records built from
-- those) isn't in s: s.answers says what is, and the pages leave the rest
-- out rather than show a zero.
local ADDON, ns = ...
local Ledger = ns.Ledger

local LC = {}

-- What a circle's figures answer (the pages leave out anything else).
LC.ANSWERS = {
    tally = { kd = true, foes = true, avenged = true, wilds = true },
    records = { firstBlood = true, hour = true, longest = true, smallest = true },
    land = { foes = true, wilds = true, top = true },
}

local function Short(name) return name and (tostring(name):gsub("%-.*$", "")) or nil end

-- A person entry decoded, once per circle.
local function Person(c, o, n)
    local pi = n and o.pmap[n]
    if not pi then return nil end
    c.pdec = c.pdec or {}
    local p = c.pdec[pi]
    if p == nil then
        p = ns.LogPack.ReadPerson(c.people[pi]) or false
        if p and p.unknown then p = false end
        c.pdec[pi] = p
    end
    return p or nil
end

-- One originator's events, decoded (versions this client knows), cached
-- until it changes.
local function Decoded(c, o)
    if o.dec and o.decAt == o.changes then return o.dec end
    local P, list = ns.LogPack, {}
    for session, recs in pairs(o.sess) do
        for num, rec in pairs(recs) do
            local e = P.Unpack(rec, session)
            if e and not e.unknown then
                e.session, e.num = session, num
                if e.person and e.kind ~= "W" then e.p = Person(c, o, e.person) end
                list[#list + 1] = e
            end
        end
    end
    o.dec, o.decAt = list, o.changes
    return list
end
LC.Decoded = Decoded

---------------------------------------------------------------------------
-- Counting
---------------------------------------------------------------------------

local function Add(t, k, n) t[k] = (t[k] or 0) + (n or 1) end

local function NewAcc()
    local s = Ledger.Empty()
    s.answers, s.circle = LC.ANSWERS, true
    local T = { names = {}, lands = {}, hours = {} }
    for h = 0, 23 do T.hours[h] = 0 end
    return { s = s, T = T, chains = {}, times = {}, distinct = {},
        fdistinct = 0, foeCount = {}, foeInfo = {}, struck = {}, struckInfo = {}, here = {}, raw = {},
        takers = {} }
end

local function Land(A, map)
    if not map or not Ledger.IsLand(map) then return nil end
    local l = A.s.lands[map]
    if not l then
        l = { kills = 0, deaths = 0, best = 0, foes = 0, wilds = 0 }
        A.s.lands[map] = l
        A.here[map] = { foes = {}, count = {} }
    end
    return l
end

local function TLand(A, map)
    if not map or not Ledger.IsLand(map) then return nil end
    local L = A.T.lands[map]
    if not L then L = { kills = 0, deaths = 0 } A.T.lands[map] = L end
    return L
end

-- 3.10.1: each player's kills and deaths per land, for the HUD's zone
-- block (s.landWho[map][name] = { name, class, kills, deaths }); kills
-- marked shared left out, as in the land totals, so the rows add up to them.
local function LandWho(A, map, row, k, d)
    if not map or not Ledger.IsLand(map) then return end
    local lw = A.s.landWho or {}
    A.s.landWho = lw
    local m = lw[map] or {}
    lw[map] = m
    local r = m[row.name]
    if not r then r = { row.name, row.class, 0, 0 } m[row.name] = r end
    r[2] = r[2] or row.class
    r[3], r[4] = r[3] + k, r[4] + d
end

local function Row(A, o)
    local r = A.T.names[o.norm]
    if not r then
        r = { name = o.name, kills = 0, deaths = 0, ks = 0, victims = {} }
        A.T.names[o.norm] = r
    end
    r.class = r.class or o.cls
    if (o.lvl or 0) > (r.level or 0) then r.level = o.lvl end
    return r
end

local function Kill(A, e, who, row)
    local s, t = A.s, e.t
    local p = e.p
    row.kills = row.kills + 1
    if p and p.name then
        row.victims[#row.victims + 1] = { n = Short(p.name), f = p.name, c = p.class, t = t }
    end
    -- the player's own feats: counted whether or not the kill is marked shared
    if e.tier then
        Add(A.chains, e.tier)
        local n = math.min(e.tier, 5)
        if not s.multiLast[n] or t > s.multiLast[n] then s.multiLast[n] = t end
    end
    if e.feat == "avenged" then s.tally.avenged = s.tally.avenged + 1 end
    A.times[who] = A.times[who] or {}
    table.insert(A.times[who], t)
    if e.shared then row.ks = row.ks + 1 return end
    local tl = s.tally
    tl.kills = tl.kills + 1
    Add(s.hours, Ledger.Hour(t))
    Add(s.weekdays, Ledger.Weekday(t))
    local day = Ledger.CalDay(s, t)
    day.k = day.k + 1
    if e.map then day.zones[e.map] = true end
    Add(s.slain, p and p.class or "unknown")
    Add(s.who.levels, Ledger.Band(e.lv))
    Add(s.who.races, p and p.race or "unknown")
    Add(s.who.guilds, p and p.guild or "none")
    local land, TL = Land(A, e.map), TLand(A, e.map)
    if TL then TL.kills = TL.kills + 1 end
    LandWho(A, e.map, row, 1, 0)
    Add(A.T.hours, ns.LogPack.HourOf(t))
    local f = p and p.name
    if f then
        A.distinct[f] = true
        A.foeCount[f] = (A.foeCount[f] or 0) + 1
        local i = A.foeInfo[f]
        if not i or t > (i.last or 0) then A.foeInfo[f] = { last = t, n = Short(f), c = p.class, lv = e.lv, gu = p.guild } end
        if land then
            local here = A.here[e.map]
            here.foes[f] = true
            Add(here.count, f)
            local h, top = here.count[f], land.top
            if not top or h > top.count or (h == top.count and t > (top.t or 0)) then
                land.top = { f = f, n = Short(f), count = h, t = t, c = p.class, lv = e.lv, ra = p.race, gu = p.guild }
            end
        end
    end
    if land then land.kills = land.kills + 1 end
    local where = { t = t, map = e.map, n = Short(f), f = f, char = who }
    Ledger.Offer(s.records, "firstBlood", where)
    if type(e.lv) == "number" and e.lv > 0 then
        Ledger.Offer(s.records, "smallest", { lv = e.lv, t = t, map = e.map, n = Short(f), f = f,
            c = p and p.class, ra = p and p.race, gu = p and p.guild, char = who })
    end
end

-- A streak that ended at n reached every title up to n: 3, 5, 10, 15, and
-- 20 once for each of 20, 30, 40...
local function StreakTitles(s, n, t)
    for _, tier in ipairs({ 3, 5, 10, 15 }) do
        if n >= tier then
            Add(s.streaks, tier)
            if not s.streakLast[tier] or t > s.streakLast[tier] then s.streakLast[tier] = t end
        end
    end
    if n >= 20 then
        Add(s.streaks, 20, math.floor(n / 10) - 1)
        if not s.streakLast[20] or t > s.streakLast[20] then s.streakLast[20] = t end
    end
end

local function Death(A, e, who, row)
    local s, t, p = A.s, e.t, e.p
    row.deaths = row.deaths + 1
    s.tally.deaths = s.tally.deaths + 1
    local n = e.streak or 0
    if n > s.tally.best then s.tally.best = n end
    if n > 0 then
        Ledger.Offer(s.records, "longest", { n = n, t = t, map = e.map, char = who })
        StreakTitles(s, n, t)
    end
    local day = Ledger.CalDay(s, t)
    day.d = day.d + 1
    if n > (day.best or 0) then day.best = n end   -- a circle knows a streak when a death ends it
    if e.map then day.zones[e.map] = true end
    Add(s.slew, p and p.class or "unknown")
    local f = p and p.name
    if f then
        Add(A.struck, f)
        local i = A.struckInfo[f]
        if not i or t > (i.last or 0) then A.struckInfo[f] = { last = t, n = Short(f), c = p.class, lv = e.lv, gu = p.guild } end
    end
    local land, TL = Land(A, e.map), TLand(A, e.map)
    if land then
        land.deaths = land.deaths + 1
        if n > land.best then land.best = n end
    end
    if TL then TL.deaths = TL.deaths + 1 end
    LandWho(A, e.map, row, 0, 1)
end

local function Wilds(A, e, who)
    local s, t = A.s, e.t
    local w = s.wilds
    s.tally.wilds = s.tally.wilds + 1
    w.total = w.total + 1
    local land = Land(A, e.map)
    if land then land.wilds = land.wilds + 1 end
    if e.map then Add(w.lands, e.map) end
    Add(w.hours, Ledger.Hour(t))
    if e.how then
        local key = e.how .. "|" .. (e.cause or "")
        w.byKey = w.byKey or {}
        local c = w.byKey[key]
        if not c then c = { cause = e.cause, how = e.how, kind = e.ckind, n = 0 } w.byKey[key] = c end
        c.n = c.n + 1
        Ledger.NoteCause(c, { map = e.map, place = e.place, t = t, lv = e.lv, who = who })
    else
        w.unrecorded = w.unrecorded + 1
    end
    Add(A.takers, who)
    A.raw[#A.raw + 1] = { map = e.map, x = e.x, y = e.y, place = e.place, t = t, who = who }
end

-- A fold's totals: what it holds and no more (no days, feats or killers).
local function Fold(A, f, row)
    local s, tl = A.s, A.s.tally
    row.kills, row.deaths, row.ks = row.kills + f.kills, row.deaths + f.deaths, row.ks + f.ks
    tl.kills, tl.deaths = tl.kills + f.kills - f.ks, tl.deaths + f.deaths
    if f.best > tl.best then tl.best = f.best end
    if f.best > 0 then Ledger.Offer(s.records, "longest", { n = f.best, char = row.name }) end
    for m, v in pairs(f.maps) do
        local land, TL = Land(A, m), TLand(A, m)
        if land then land.kills, land.deaths = land.kills + v[1] - v[3], land.deaths + v[2] end
        if TL then TL.kills, TL.deaths = TL.kills + v[1] - v[3], TL.deaths + v[2] end
        LandWho(A, m, row, v[1] - v[3], v[2])
    end
    for h = 0, 23 do
        local n = f.hours[h][1] - f.hours[h][2]
        if n > 0 then
            Add(s.hours, Ledger.LocalHour(h), n)
            Add(A.T.hours, h, n)
        end
    end
    for ci, v in pairs(f.classes) do
        local n = v[1] - v[2]
        if n > 0 then Add(s.slain, ns.LogPack.CLASSES[ci] or "unknown", n) end
    end
    for _, g in ipairs(f.guilds) do Add(s.who.guilds, g[1], g[2]) end
    for _, e in ipairs(f.foes) do
        local n = e[2] - e[3]
        if n > 0 then
            A.distinct[e[1]] = true
            A.foeCount[e[1]] = (A.foeCount[e[1]] or 0) + n
            A.foeInfo[e[1]] = A.foeInfo[e[1]] or { n = Short(e[1]) }
        end
    end
    A.fdistinct = A.fdistinct + f.fdistinct
end

-- The most kills in any hour, by one player, starting at a kill.
local function HourRecords(A)
    for who, times in pairs(A.times) do
        table.sort(times)
        local j = 1
        for i = 1, #times do
            if j < i then j = i end
            while times[j + 1] and times[j + 1] < times[i] + 3600 do j = j + 1 end
            Ledger.Offer(A.s.records, "hour", { n = j - i + 1, t = times[i], char = who })
        end
    end
end

local function Finish(A)
    local s = A.s
    for n = 2, 4 do s.multi[n] = (A.chains[n] or 0) - (A.chains[n + 1] or 0) end
    s.multi[5] = A.chains[5] or 0 -- a chain of five or more is one bloodbath: the kills that reached five
    for _ in pairs(A.distinct) do s.tally.foes = s.tally.foes + 1 end
    s.tally.foes = s.tally.foes + A.fdistinct
    HourRecords(A)
    s.foes.slain = Ledger.TopTen(A.foeCount, A.foeInfo)
    s.foes.struck = Ledger.TopTen(A.struck, A.struckInfo)
    for map, here in pairs(A.here) do
        local l = s.lands[map]
        for _ in pairs(here.foes) do l.foes = l.foes + 1 end
        if l.top then l.top.t = nil end
    end
    local takers = {}
    for who, n in pairs(A.takers) do takers[#takers + 1] = { name = who, n = n } end
    table.sort(takers, function(a, b) if a.n ~= b.n then return a.n > b.n end return a.name < b.name end)
    s.wilds.takers = takers
    s.wilds.raw = A.raw
    local T = A.T
    for _, r in pairs(T.names) do
        table.sort(r.victims, function(a, b) return a.t > b.t end)
        for i = #r.victims, (ns.Log.VICTIMS or 20) + 1, -1 do r.victims[i] = nil end
    end
    T.first = s.first
    Ledger.Finish(s)
    return s
end

-- Every originator of the circles once by identity: per originator key,
-- the fold that reaches furthest, and the circles that hold it.
local function Origins(circles)
    local Log = ns.Log
    local by, order = {}, {}
    for _, c in ipairs(circles) do
        for _, o in ipairs(c.origins) do
            -- 3.9.0: in your own circle, only yours and accepted allies'
            -- not hidden from your pages (AlliesSync.Shown)
            if not c.forgot[o.norm] and (not ns.AlliesSync or ns.AlliesSync.Shown(c, o, true)) then
                local b = by[o.key]
                if not b then b = { o = o, list = {} } by[o.key] = b order[#order + 1] = b end
                b.list[#b.list + 1] = { c, o }
                local mark = Log.FoldMark(o) or 0
                if o.fold and mark > (b.mark or -1) then b.fold, b.foldTo, b.mark = o.fold, o.foldTo, mark end
            end
        end
    end
    return order
end

-- fn(e) for every event of one originator, each (session, number) once
-- whichever circle holds it; folded: those its fold covers too.
local function EachEvent(b, folded, fn)
    local seen, cover = {}, not folded and b.foldTo or {}
    for _, co in ipairs(b.list) do
        for _, e in ipairs(Decoded(co[1], co[2])) do
            local id = e.session .. ":" .. e.num
            if not seen[id] and not (cover[e.session] and e.num <= cover[e.session]) then
                seen[id] = true
                fn(e)
            end
        end
    end
end

-- 3.10.6: everyone in a view and each of their kills and deaths still held
-- one by one (Fights.lua): { { name, class, level, mine, ev = { e } } }.
function LC.People(view)
    local Log = ns.Log
    local out, by = {}, {}
    for _, b in ipairs(Origins(Log and Log.Circles and Log.Circles(view) or {})) do
        -- a reinstalled Warpath is a new originator but the same person
        local p = by[b.o.norm]
        if not p then
            p = { name = b.o.name, mine = Log.Mine and Log.Mine(b.o) or false, ev = {} }
            by[b.o.norm], out[#out + 1] = p, p
        end
        for _, co in ipairs(b.list) do
            p.class = p.class or co[2].cls
            if (co[2].lvl or 0) > (p.level or 0) then p.level = co[2].lvl end
        end
        EachEvent(b, true, function(e) if e.kind == "K" or e.kind == "D" then p.ev[#p.ev + 1] = e end end)
    end
    return out
end

function LC.Build(circles)
    local Log = ns.Log
    local order = Origins(circles)
    local A = NewAcc()
    for _, b in ipairs(order) do
        local row = Row(A, b.o)
        local who = b.o.name
        -- 3.9.0 (test13 L2): whether anyone but your own characters adds a
        -- fight, so the Allies view can say when it only holds yours
        local theirs = not (Log.Mine and Log.Mine(b.o))
        if b.fold then Fold(A, b.fold, row) if theirs then A.s.othersFought = true end end
        for _, co in ipairs(b.list) do Row(A, co[2]) end
        EachEvent(b, false, function(e)
            if not A.s.first or e.t < A.s.first then A.s.first = e.t end
            if theirs and (e.kind == "K" or e.kind == "D") then A.s.othersFought = true end
            if e.kind == "K" then Kill(A, e, who, row)
            elseif e.kind == "D" then Death(A, e, who, row)
            elseif e.kind == "W" then Wilds(A, e, who) end
        end)
    end
    local s = Finish(A)
    s.T = A.T
    return s
end

---------------------------------------------------------------------------
-- The pages' entry, cached
---------------------------------------------------------------------------

local cache = {}

local function Sig(circles)
    local out = {}
    for _, c in ipairs(circles) do out[#out + 1] = c.id .. "#" .. c.changes end
    return table.concat(out, "|")
end

function LC.Data(view)
    local Log = ns.Log
    if not (Log and Log.Circles) then return nil end
    local circles = Log.Circles(view)
    if #circles == 0 then return nil end
    local sig = Sig(circles)
    local hit = cache[view]
    if hit and hit.sig == sig then return hit.s end
    local s = LC.Build(circles)
    s.view = view
    cache[view] = { sig = sig, s = s }
    return s
end

-- What a view holds, as a word that changes when it does.
function LC.Sig(view) return ns.Log and ns.Log.Circles and Sig(ns.Log.Circles(view)) or "" end

function LC.Invalidate() cache = {} end

ns.LedgerCircle = LC
