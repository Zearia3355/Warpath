-- Warpath: LogSeed
-- A character's first run with the guild log (guild-sync-plan.md, "The
-- first run"): its all-time figures become a starting fold, and its own
-- kill and PvP death pins inside the detail window become numbered events.
-- The fold counts only what the events don't, so nothing counts twice.
--
-- Built only from saved data, in a fixed order, under a fixed identity
-- (originator name@"seed", session = the seed version), so a run after a
-- crash produces the same bytes and guildmates see nothing new. The
-- window is measured back from the newest pin, not from now, for the
-- same reason. Reads per-character data; never writes it.
local ADDON, ns = ...
local P = ns.LogPack

local Seed = {}

local function Norm(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end

-- The shared mark for an old pin (Claude's call). A pin's .with names the
-- guildmates who also had credit, whichever of you reported first, so both
-- sides' pins carry it. The one whose name sorts first counts the kill in
-- guild totals; everyone else's is marked shared. Each side decides alone
-- and the guild counts the kill once.
local function SharedPin(m, me)
    if type(m.with) ~= "table" then return nil end
    for _, n in ipairs(m.with) do
        if type(n) == "string" and Norm(n) < me then return true end
    end
end
Seed.SharedPin = SharedPin

local function Counted(m) return m[4] == "kill" or (m[4] == "death" and m.pvp) end

-- db: the character's saved data; name: its name; days: the window.
-- Returns { events = { decoded events, numbered }, people = { [n] = entry },
-- fold = a fold }.
function Seed.Build(db, name, days, version)
    local me = Norm(name)
    local all, anchor = {}, nil
    for mapID, z in pairs(db.maps or {}) do
        for idx, m in ipairs(z.marks or {}) do
            local t = m[3]
            if type(t) == "number" and Counted(m) then
                all[#all + 1] = { m = m, map = mapID, idx = idx, t = t }
                if not anchor or t > anchor then anchor = t end
            end
        end
    end
    table.sort(all, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        if a.map ~= b.map then return a.map < b.map end
        return a.idx < b.idx
    end)
    local start = (anchor or 0) - days * 86400
    local out = { events = {}, people = {} }
    local pnum, np = {}, 0
    local f = P.EmptyFold()
    f.seed, f.best = version, math.max(0, math.floor(db.bestStreak or 0))
    local inK, inD, inFoe, outFoeShared, outShared = {}, {}, {}, {}, {}
    local kills, deaths = 0, 0
    local foes, guilds = {}, {}
    for _, r in ipairs(all) do
        local m, kill = r.m, r.m[4] == "kill"
        local who = kill and (m.f or m.n) or (m.kf or m.kn)
        local sh = kill and SharedPin(m, me) or nil
        if r.t >= start then
            local person = 0
            if who or (kill and m.c) or (not kill and m.kc) then
                local entry = P.Person({ name = who, class = kill and m.c or m.kc, race = m.ra, guild = m.gu })
                person = pnum[entry]
                if not person then np = np + 1 person = np pnum[entry] = np out.people[np] = entry end
            end
            local e = { num = #out.events + 1, t = r.t, kind = kill and "K" or "D", shared = sh,
                pvp = (not kill) or nil, person = person, map = r.map, x = m[1], y = m[2], lv = m.lv,
                tier = kill and m.mk or nil, feat = kill and m.ft or nil, streak = 0 }
            out.events[#out.events + 1] = e
            if kill then
                kills, inK[r.map] = kills + 1, (inK[r.map] or 0) + 1
                if who then inFoe[who] = (inFoe[who] or 0) + 1 end
            else
                deaths, inD[r.map] = deaths + 1, (inD[r.map] or 0) + 1
            end
        elseif kill then
            -- older pins: what the fold's hours, classes, guilds and shared
            -- marks start from (the plan: "those totals start from what the
            -- pins hold")
            local s = sh and 1 or 0
            local h = f.hours[P.HourOf(r.t)]
            h[1], h[2] = h[1] + 1, h[2] + s
            local ci = 0
            for i, c in ipairs(P.CLASSES) do if c == m.c then ci = i end end
            local c = f.classes[ci] or { 0, 0 }
            f.classes[ci], c[1], c[2] = c, c[1] + 1, c[2] + s
            if m.gu then guilds[m.gu] = { (guilds[m.gu] and guilds[m.gu][1] or 0) + 1 } end
            outShared[r.map] = (outShared[r.map] or 0) + s
            if who and sh then outFoeShared[who] = (outFoeShared[who] or 0) + 1 end
        end
    end
    f.kills = math.max(0, (db.kills or 0) - kills)
    f.deaths = math.max(0, (db.deaths or 0) - deaths)
    for mapID, z in pairs(db.maps or {}) do
        local k = math.max(0, (z.kills or 0) - (inK[mapID] or 0))
        local d = math.max(0, (z.pdeaths or 0) - (inD[mapID] or 0))
        if k > 0 or d > 0 then
            local ks = math.min(k, outShared[mapID] or 0)
            f.maps[mapID] = { k, d, ks }
            f.ks = f.ks + ks
        end
    end
    for full, n in pairs(db.victims or {}) do
        local left = (tonumber(n) or 0) - (inFoe[full] or 0)
        if type(full) == "string" and left > 0 then foes[full] = { left, math.min(left, outFoeShared[full] or 0) } end
    end
    local frest, frestS, distinct, grest
    f.foes, frest, frestS, distinct = P.Cut(foes)
    f.frest, f.frestShared, f.fdistinct = frest, frestS, distinct
    f.guilds, grest = P.Cut(guilds)
    for _, g in ipairs(f.guilds) do g[3] = nil end
    f.grest = grest
    out.fold = f
    return out
end

-- Seed the open circle c from this character's saved data.
function Seed.Run(c)
    local Log = ns.Log
    local name = Log.MyName() -- "First Last", as guildmates know you
    local b = Seed.Build(ns.db or {}, name, Log.WINDOW_DAYS, Log.SEED)
    local f = b.fold
    if #b.events == 0 and f.kills == 0 and f.deaths == 0 then return 0 end -- nothing to seed
    local o = Log.Origin(c, name, "seed")
    for n, entry in pairs(b.people) do
        if not o.pmap[n] then Log.SetPerson(o, n, Log.Intern(c, entry)) end
    end
    if not o.foldRaw then Log.SetFold(c, o, P.PackFold(b.fold)) end
    local session = Log.SEED
    for _, e in ipairs(b.events) do
        local day = P.DayOf(e.t)
        if not Log.Held(o, session, e.num) and (o.perDay[day] or 0) < Log.DAY_CAP then
            Log.Put(c, o, session, e.num, P.Pack(e, session), e.t)
        end
    end
    return #b.events
end

---------------------------------------------------------------------------
-- The wilds seed (3.9.0): this character's past deaths to the wilds as
-- wilds events (LogPack version 2), so a circle's Wilds page has them. A
-- seed of its own beside the first one, which it never touches: the same
-- originator (name@"seed"), session Log.WILDS_SEED, numbered by time, and
-- only deaths before `cutoff` (the time it first ran, saved), so a second
-- run, or a run into a circle opened later, makes the same bytes. Deaths
-- before 3.8.5 have no cause: they go with how "" and the page counts
-- them as not recorded.
---------------------------------------------------------------------------

function Seed.BuildWilds(db, cutoff)
    local all = {}
    for mapID, z in pairs(db.maps or {}) do
        for idx, m in ipairs(z.marks or {}) do
            local t = m[3]
            if type(t) == "number" and t < cutoff and m[4] == "death" and not m.pvp then
                all[#all + 1] = { m = m, map = mapID, idx = idx, t = t }
            end
        end
    end
    table.sort(all, function(a, b)
        if a.t ~= b.t then return a.t < b.t end
        if a.map ~= b.map then return a.map < b.map end
        return a.idx < b.idx
    end)
    local out = {}
    for i, r in ipairs(all) do
        local m = r.m
        out[i] = { num = i, t = r.t, kind = "W", map = r.map, x = m[1], y = m[2], lv = m.my,
            how = m.how, cause = m.cause, ckind = m.ct, place = m.pl }
    end
    return out
end

-- Seed circle c; returns how many were filed.
function Seed.RunWilds(c, cutoff)
    local Log = ns.Log
    local list = Seed.BuildWilds(ns.db or {}, cutoff)
    if #list == 0 then return 0 end
    local o = Log.Origin(c, Log.MyName(), "seed")
    local session, n = Log.WILDS_SEED, 0
    for _, e in ipairs(list) do
        local day = P.DayOf(e.t)
        if not Log.Held(o, session, e.num) and (o.perDay[day] or 0) < Log.DAY_CAP then
            Log.Put(c, o, session, e.num, P.PackWilds(e, session), e.t)
            n = n + 1
        end
    end
    return n
end

ns.LogSeed = Seed
