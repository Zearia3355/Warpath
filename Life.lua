-- Warpath: the life recorder (3.10). How this character's time is spent,
-- kept now so a later chapter of the Chronicle can tell the character's life
-- from the start. It draws nothing, says nothing in chat and sends nothing
-- to anyone: it only writes db.life. Brief: chronicle-life/recorder-brief.md
-- (Joe, 2026-12-18: "Yes" to a silent recorder in 3.10).
--
-- Saved, per character, never trimmed (kept small instead):
--   db.life.rows  = oldest first. While levelling, one row per level; at the
--                   top level, one per 30 days of play (the play clock's days,
--                   db.play.days: a calendar day you don't play doesn't count).
--                   The open row (the last) is a table; a closed row is packed
--                   into one string of base-36 numbers in Life.ROW_KEYS order,
--                   read back with Life.Row(i).
--     lv / mo     level, or month of play at the top level (mo also keeps d0,
--                 the play day it opened on)
--     t0, t1      real start and end (t1 once closed)
--     dead bg dg raid air idle town world
--                 seconds, exactly one per second played, in that order of
--                 precedence (a ghost on a flight is dead; a flight is air)
--     grp, gld    seconds in a group / in a group holding a guildmate
--                 (beside the activity, not instead of it)
--     kills deaths mobs quests gold runs matches
--                 read from the counters Record, Deeds and Battle already keep,
--                 so nothing is counted twice or differently
--     lands       the three lands with the most seconds (ln = the open row's
--                 tally, cut to these three when the row closes)
--     from        the first row only: the level the book began at
--     ver         the game's version and build when the row opened (kept by
--                 number in db.life.vers)
--   db.life.mates = [name] = packed secs, dg, bg, world, first, last, class,
--                   guild (Life.Mate(name) reads one; guilds are numbered in
--                   db.life.guilds). Cap 200: the least time goes.
--   db.life.met   = [name] = packed n, last, class, side: separate meetings
--                   with another player (grouped, fought, killed by), counted
--                   again only after 30 minutes apart. Cap 200: fewest go.
--   db.life.chase = [itemID] = packed dg, boss, runs, seen, lost, got, worn:
--                   every item you rolled Need on, followed for good (see
--                   Life.Chase). Cap 100. Boss kills per dungeon are already
--                   kept untrimmed by Deeds (dgChars[..].dg[id].bosses).
--   db.life.odd   = plain counters (idleMax: the longest AFK stretch)
--   db.life.marks = { "t|kind|map|subject", ... } oldest first, cap 300 (t and
--                   map in base 36; Life.ReadMark(i) reads one):
--                   lvl (level reached), dg1 / dgc (a dungeon's first run /
--                   first clear; subject = instance ID), bg1 / bgw (a battleground's first match /
--                   first win), kill1 (first player kill), gr1 / grs (first
--                   grudge sworn / settled since the recorder began).
-- Every client read is under pcall and refuses secret values: a read that
-- fails records nothing for that second.
local ADDON, ns = ...
local Secret = ns.Secret

local Life = {}
ns.Life = Life

Life.GAP = 5            -- a gap over this (loading screen, stall) isn't counted
Life.MONTH = 30         -- days of play in a month row
Life.MATES = 200
Life.MET = 200
Life.MEET_GAP = 30 * 60 -- a meeting counts again only after this long apart
Life.MARKS = 300
Life.TOP_LANDS = 3
Life.SCAN = 5           -- seconds between reads of the other modules' counters
Life.ACTS = { "dead", "bg", "dg", "raid", "air", "idle", "town", "world" }
Life.COUNTS = { "kills", "deaths", "mobs", "quests", "gold", "runs", "matches" }

local db, gdb, L

---------------------------------------------------------------- reads

-- ok, value: ok is false when the call errors or the value is hidden. A
-- function the client doesn't have reads as ok and nil (not there = no).
local function Read(fn, ...)
    if type(fn) ~= "function" then return true, nil end
    local ok, v = pcall(fn, ...)
    if not ok or Secret(v) then return false end
    return true, v
end
Life.Read = Read

local function Str(v) return type(v) == "string" and v ~= "" and not Secret(v) and v or nil end

---------------------------------------------------------------- packing

-- Closed rows, mates and marks are kept as short strings of base-36 numbers
-- in a fixed order: a year must stay well under 40 KB, and WoW writes every
-- table key on a line of its own. Life.Row, Life.Mate and Life.ReadMark read
-- them back as tables.
local DIGITS = "0123456789abcdefghijklmnopqrstuvwxyz"
local function B36(n)
    n = math.floor((tonumber(n) or 0) + 0.5)
    if n <= 0 then return n == 0 and "" or "0" end
    local out = ""
    while n > 0 do
        local d = n % 36
        out = DIGITS:sub(d + 1, d + 1) .. out
        n = (n - d) / 36
    end
    return out
end
local function N36(s) return s and s ~= "" and tonumber(s, 36) or nil end
Life.B36, Life.N36 = B36, N36

-- Times outside the rows are kept to the minute, counted from 2026-01-01
-- (a year is four base-36 digits).
local EPOCH = 1767225600
local function TB(t) return type(t) == "number" and B36(math.max(1, math.floor((t - EPOCH) / 60))) or "" end
local function TN(s) local m = N36(s) return m and EPOCH + m * 60 or nil end
Life.TB, Life.TN = TB, TN

local function Split(s, sep)
    local out, i = {}, 0
    for v in (s .. sep):gmatch("([^" .. sep .. "]*)" .. sep) do i = i + 1 out[i] = v end
    return out, i
end

-- Row fields in order; t1 is kept as seconds after t0.
local ROW_KEYS = { "lv", "mo", "d0", "t0", "t1" }
for _, k in ipairs(Life.ACTS) do ROW_KEYS[#ROW_KEYS + 1] = k end
for _, k in ipairs({ "grp", "gld" }) do ROW_KEYS[#ROW_KEYS + 1] = k end
for _, k in ipairs(Life.COUNTS) do ROW_KEYS[#ROW_KEYS + 1] = k end
Life.ROW_KEYS = ROW_KEYS

local function PackRow(r)
    local out = {}
    for i, k in ipairs(ROW_KEYS) do
        local v = r[k]
        if k == "t1" and v and r.t0 then v = v - r.t0 end
        out[i] = type(v) == "number" and B36(v) or ""
    end
    local lands = {}
    for i, id in ipairs(r.lands or {}) do lands[i] = B36(id) end
    out[#out + 1] = table.concat(lands, " ")
    out[#out + 1] = type(r.from) == "table" and B36(r.from.lv) or ""
    -- the game version, by number in db.life.vers (it repeats row after row)
    local vn = ""
    if type(r.ver) == "string" and L then
        for i, x in ipairs(L.vers) do if x == r.ver then vn = B36(i) end end
        if vn == "" then L.vers[#L.vers + 1] = r.ver vn = B36(#L.vers) end
    end
    out[#out + 1] = vn
    return (table.concat(out, ","):gsub(",+$", ""))
end

local function UnpackRow(s)
    if type(s) == "table" then return s end
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local r = {}
    for i, k in ipairs(ROW_KEYS) do r[k] = N36(p[i]) end
    if r.t1 and r.t0 then r.t1 = r.t0 + r.t1 end
    local n = #ROW_KEYS
    if p[n + 1] and p[n + 1] ~= "" then
        r.lands = {}
        for id in p[n + 1]:gmatch("%w+") do r.lands[#r.lands + 1] = N36(id) end
    end
    if p[n + 2] and p[n + 2] ~= "" then r.from = { lv = N36(p[n + 2]) } end
    if p[n + 3] and p[n + 3] ~= "" then r.ver = L and L.vers[N36(p[n + 3]) or 0] end
    return r
end
Life.PackRow, Life.UnpackRow = PackRow, UnpackRow

-- Classes and guilds of companions are kept once, by number (db.life.names).
local CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
local CLASS_N = {}
for i, c in ipairs(CLASSES) do CLASS_N[c] = i end
local function GuildNo(g)
    if not g then return "" end
    local list = L.guilds
    for i, x in ipairs(list) do if x == g then return B36(i) end end
    list[#list + 1] = g
    return B36(#list)
end

local MATE = { "s", "dg", "bg", "w", "f", "l" }
local MATE_T = { f = true, l = true }
local function UnpackMate(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local m = {}
    for j, k in ipairs(MATE) do m[k] = (MATE_T[k] and TN(p[j]) or N36(p[j])) or 0 end
    m.class = CLASSES[N36(p[7]) or 0]
    local g = N36(p[8])
    m.guild = g and L and L.guilds[g] or nil
    return m
end
local function PackMate(m)
    local t = {}
    for j, k in ipairs(MATE) do t[j] = MATE_T[k] and TB(m[k]) or B36(m[k] or 0) end
    t[7] = m.class and CLASS_N[m.class] and B36(CLASS_N[m.class]) or ""
    t[8] = GuildNo(m.guild)
    return (table.concat(t, ","):gsub(",+$", ""))
end
Life.PackMate, Life.UnpackMate = PackMate, UnpackMate

---------------------------------------------------------------- storage

local function Store()
    if not db then return nil end
    local l = type(db.life) == "table" and db.life or {}
    db.life = l
    l.rows = type(l.rows) == "table" and l.rows or {}
    l.mates = type(l.mates) == "table" and l.mates or {}
    l.odd = type(l.odd) == "table" and l.odd or {}
    l.marks = type(l.marks) == "table" and l.marks or {}
    l.guilds = type(l.guilds) == "table" and l.guilds or {}
    l.met = type(l.met) == "table" and l.met or {}
    l.chase = type(l.chase) == "table" and l.chase or {}
    l.bosses = type(l.bosses) == "table" and l.bosses or {}
    l.vers = type(l.vers) == "table" and l.vers or {}
    return l
end

local function MaxLevel()
    local ok, v = Read(GetMaxPlayerLevel)
    return ok and type(v) == "number" and v > 0 and v or 60
end

-- Days played so far on the play clock (Warpath.lua's db.play).
local function PlayDays()
    if ns.PlayNow then pcall(ns.PlayNow) end
    return db and type(db.play) == "table" and db.play.days or 0
end

local function Open() local rows = L and L.rows return rows and type(rows[#rows]) == "table" and rows[#rows] or nil end
Life.Open = Open

local function Close(r)
    r.t1 = time()
    if type(r.ln) == "table" then
        local list = {}
        for id, s in pairs(r.ln) do list[#list + 1] = { id = id, s = s } end
        table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.id < b.id end)
        r.lands = {}
        for i = 1, math.min(Life.TOP_LANDS, #list) do r.lands[i] = list[i].id end
    end
    L.rows[#L.rows] = PackRow(r)
end

-- "1.60.1.12345": the game's version and build (GetBuildInfo), so the
-- writer can later cut the life into patch editions.
local function Ver()
    local ok, v, build = pcall(GetBuildInfo)
    if not ok or type(v) ~= "string" or Secret(v) or Secret(build) then return nil end
    return (type(build) == "string" or type(build) == "number") and build ~= "" and (v .. "." .. build) or v
end
Life.Ver = Ver

local function NewRow(level)
    local r = { t0 = time(), ver = Ver() }
    if level >= MaxLevel() then
        local last = L.rows[#L.rows]
        local mo = last and UnpackRow(last).mo
        r.mo, r.d0 = (mo or 0) + 1, PlayDays()
    else
        r.lv = level
    end
    if #L.rows == 0 then r.from = { lv = level } end
    L.rows[#L.rows + 1] = r
    return r
end

-- The row this second belongs to: a new level, or a month of play gone by
-- at the top level, closes the open one.
local function Row(level)
    if not L then return nil end
    if type(level) ~= "number" or level < 1 then
        local ok, v = Read(UnitLevel, "player")
        if not ok or type(v) ~= "number" or v < 1 then return Open() end
        level = v
    end
    local r = Open()
    if r then
        local top = level >= MaxLevel()
        if top and r.mo then
            if PlayDays() - (r.d0 or 0) < Life.MONTH then return r end
        elseif not top and r.lv == level then
            return r
        elseif not top and r.mo then
            return r -- a level read low at the top (never seen); keep the month
        end
        Close(r)
    end
    return NewRow(level)
end
Life.Row = function(i)
    if not L then return nil end
    return UnpackRow(L.rows[i])
end
Life.Current = Row

---------------------------------------------------------------- marks

local function MarkCount(kind)
    local n = 0
    for _, s in ipairs(L.marks) do if s:match("^%w*|([^|]*)|") == kind then n = n + 1 end end
    return n
end

-- kind, subject, map: one durable line. Over the cap, the kind with the most
-- marks loses its newest (the oldest of a kind are the turning points).
function Life.Mark(kind, subject, map)
    if not L then return end
    if type(map) ~= "number" then
        local ok, v = Read(C_Map and C_Map.GetBestMapForUnit, "player")
        map = ok and type(v) == "number" and v or nil
    end
    local s = (tostring(subject or ""):gsub("|", ""))
    L.marks[#L.marks + 1] = ("%s|%s|%s|%s"):format(TB(time()), kind, map and B36(map) or "", s)
    if #L.marks > Life.MARKS then
        local by = {}
        for i, m in ipairs(L.marks) do
            local k = m:match("^%w*|([^|]*)|") or ""
            by[k] = by[k] or {}
            local b = by[k]
            b[#b + 1] = i
        end
        local worst
        for _, list in pairs(by) do if not worst or #list > #worst then worst = list end end
        table.remove(L.marks, worst[#worst])
    end
end

-- "t|kind|map|subject" -> { t, k, z, s }
function Life.ReadMark(i)
    local m = L and L.marks[i]
    if type(m) ~= "string" then return nil end
    local t, k, z, s = m:match("^(%w*)|([^|]*)|([^|]*)|(.*)$")
    return { t = TN(t), k = k, z = N36(z), s = s ~= "" and s or nil }
end
Life.MarkCount = function(kind) return L and MarkCount(kind) or 0 end

---------------------------------------------------------------- counters

-- What the other modules have counted so far for this character. Life adds
-- the growth since the last look to the open row, so each count lands where
-- Record, Deeds and Battle already put it, and never twice.
local function Totals()
    local t = { kills = db.kills or 0, deaths = db.deaths or 0, mobs = 0, quests = 0, gold = 0, runs = 0, matches = 0,
        dg = {}, bg = {}, kos = {}, kosN = 0 }
    for _, z in pairs(type(db.zstat) == "table" and db.zstat or {}) do
        if type(z) == "table" then
            t.mobs, t.quests, t.gold = t.mobs + (z.mobs or 0), t.quests + (z.quests or 0), t.gold + (z.gold or 0)
        end
    end
    local key = ns.myFull or ns.myName
    local R = key and gdb and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    for id, d in pairs(type(R) == "table" and type(R.dg) == "table" and R.dg or {}) do
        t.runs = t.runs + (d.runs or 0)
        t.dg[id] = { runs = d.runs or 0, clear = d.best ~= nil, name = d.name, log = type(d.log) == "table" and d.log or nil }
    end
    t.kept = type(R) == "table" and type(R.kept) == "table" and R.kept or nil
    local B = key and gdb and type(gdb.bgChars) == "table" and gdb.bgChars[key]
    for bg, x in pairs(type(B) == "table" and type(B.totals) == "table" and B.totals or {}) do
        t.matches = t.matches + (x.n or 0)
        t.bg[bg] = { n = x.n or 0, w = x.w or 0 }
    end
    for name, r in pairs(gdb and type(gdb.kos) == "table" and gdb.kos or {}) do
        t.kosN = t.kosN + 1
        t.kos[name] = type(r) == "table" and r.settled or 0
    end
    return t
end

-- The chase (db.life.chase): an item you rolled Need on, followed for good
-- (Deeds keeps only a dungeon's last 10 runs). The story's real foe is often
-- the boots that wouldn't drop, not the dungeon (Joe, 2026-12-18: 23 runs of
-- Lower Blackrock Spire for one pair). [itemID] = packed
--   dg (instance ID), boss (number in db.life.bosses), runs (runs of that
--   dungeon so far, frozen when you won it), seen (times it dropped for
--   anyone, counted from the runs Deeds still had when the chase began),
--   lost (rolls you lost on it), got (when you won it), worn (when it passed
--   Deeds' kept-on check). Cap CHASE: the shortest chase goes.
Life.CHASE = 100
local CHASE = { "dg", "boss", "runs", "seen", "lost", "got", "worn" }
local CHASE_T = { got = true, worn = true }
local function UnpackChase(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local c = {}
    for j, k in ipairs(CHASE) do c[k] = CHASE_T[k] and TN(p[j]) or N36(p[j]) end
    c.boss = c.boss and L and L.bosses[c.boss] or nil
    for _, k in ipairs({ "runs", "seen", "lost" }) do c[k] = c[k] or 0 end
    return c
end
local function BossNo(name)
    if not name then return nil end
    for i, x in ipairs(L.bosses) do if x == name then return i end end
    L.bosses[#L.bosses + 1] = name
    return #L.bosses
end
local function PackChase(c)
    local t = {}
    for j, k in ipairs(CHASE) do
        local v = c[k]
        if k == "boss" then v = BossNo(Str(v)) end
        t[j] = CHASE_T[k] and TB(v) or B36(v or 0)
    end
    return (table.concat(t, ","):gsub(",+$", ""))
end
Life.UnpackChase, Life.PackChase = UnpackChase, PackChase
function Life.Chase(id) return L and UnpackChase(L.chase[id]) end

local function ItemId(link) return type(link) == "string" and not Secret(link) and tonumber(link:match("item:(%d+)")) or nil end

-- One finished run's drops (Deeds' newest log entry for the dungeon).
local function ChaseRun(id, d, entry)
    local now = time()
    for _, e in ipairs(type(entry.drops) == "table" and entry.drops or {}) do
        local item = ItemId(e.item)
        if item then
            local c = UnpackChase(L.chase[item])
            if not c and e.kind == "need" then
                c = { dg = id, boss = e.boss, runs = 0, seen = 0, lost = 0 }
                -- the earlier runs Deeds still has
                for _, old in ipairs(d.log) do
                    if old ~= entry then
                        for _, x in ipairs(type(old.drops) == "table" and old.drops or {}) do
                            if ItemId(x.item) == item then c.seen = c.seen + 1 end
                        end
                    end
                end
            end
            if c then
                c.seen = c.seen + 1
                c.boss = c.boss or e.boss
                if e.me then
                    c.got = c.got or now
                elseif e.kind == "need" or e.kind == "greed" then
                    c.lost = c.lost + 1
                end
                if not c.got or c.got == now then c.runs = d.runs end
                L.chase[item] = PackChase(c)
            end
        end
    end
    local n, worst, wr = 0, nil, nil
    for k, str in pairs(L.chase) do
        n = n + 1
        local c = UnpackChase(str)
        if not wr or c.runs < wr or (c.runs == wr and k < worst) then worst, wr = k, c.runs end
    end
    if n > Life.CHASE and worst then L.chase[worst] = nil end
end

local function ChaseWorn(kept)
    for _, k in ipairs(kept or {}) do
        local item = type(k) == "table" and ItemId(k.item)
        local c = item and UnpackChase(L.chase[item])
        if c and not c.worn then
            c.worn = type(k.t) == "number" and k.t or time()
            L.chase[item] = PackChase(c)
        end
    end
end

local seen -- the totals at the last look (memory only: set at each login)
local function Scan()
    if not (L and db) then return end
    local ok, now = pcall(Totals)
    if not ok then return end
    if not seen then seen = now return end
    local r = Row()
    if r then
        for _, k in ipairs(Life.COUNTS) do
            local d = (now[k] or 0) - (seen[k] or 0)
            if d > 0 then r[k] = (r[k] or 0) + d end
        end
    end
    if seen.kills == 0 and now.kills > 0 then Life.Mark("kill1") end
    for id, d in pairs(now.dg) do
        local was = seen.dg[id] or { runs = 0, clear = false }
        local door = ns.Atlas and ns.Atlas.DOORS and ns.Atlas.DOORS[id]
        if was.runs == 0 and d.runs > 0 then Life.Mark("dg1", id, door and door[1]) end
        if not was.clear and d.clear then Life.Mark("dgc", id, door and door[1]) end
        if d.runs > was.runs and d.log and #d.log > 0 then
            local new = math.min(d.runs - was.runs, #d.log)
            for i = #d.log - new + 1, #d.log do pcall(ChaseRun, id, { log = d.log, runs = d.runs - (#d.log - i) }, d.log[i]) end
        end
    end
    pcall(ChaseWorn, now.kept)
    for bg, b in pairs(now.bg) do
        local was = seen.bg[bg] or { n = 0, w = 0 }
        if was.n == 0 and b.n > 0 then Life.Mark("bg1", bg) end
        if was.w == 0 and b.w > 0 then Life.Mark("bgw", bg) end
    end
    if MarkCount("gr1") == 0 and now.kosN > seen.kosN then
        for name in pairs(now.kos) do
            if seen.kos[name] == nil then Life.Mark("gr1", name) break end
        end
    end
    if MarkCount("grs") == 0 then
        for name, n in pairs(now.kos) do
            if (n or 0) > (seen.kos[name] or 0) then Life.Mark("grs", name) break end
        end
    end
    seen = now
end
Life.Scan = Scan

---------------------------------------------------------------- the second

-- This second's one activity, or nil when a read failed (nothing recorded).
local function Activity()
    local ok, v = Read(UnitIsDeadOrGhost, "player")
    if not ok then return nil end
    if v then return "dead" end
    local okI, inside, kind = pcall(IsInInstance)
    if not okI or Secret(inside) or Secret(kind) then return nil end
    if inside then
        if kind == "pvp" or kind == "arena" then return "bg" end
        if kind == "raid" then return "raid" end
        return "dg"
    end
    ok, v = Read(UnitOnTaxi, "player")
    if not ok then return nil end
    if v then return "air" end
    ok, v = Read(UnitIsAFK, "player")
    if not ok then return nil end
    if v then return "idle" end
    ok, v = Read(IsResting)
    if not ok then return nil end
    if v then return "town" end
    return "world"
end
Life.Activity = Activity

-- Who you're grouped with: { { name, class, guild } }. Names that read
-- hidden are left out.
local function Members()
    local list = {}
    local okG, grouped = Read(IsInGroup)
    if not okG or not grouped then return list, false end
    local okR, raid = Read(IsInRaid)
    local units = {}
    if okR and raid then
        local okN, n = Read(GetNumGroupMembers)
        for i = 1, math.min(40, okN and type(n) == "number" and n or 40) do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    local _, me = Read(UnitName, "player")
    for _, u in ipairs(units) do
        local ok, name = Read(UnitName, u)
        name = ok and Str(name)
        if name and name ~= me and name ~= UNKNOWNOBJECT then
            local _, _, class = pcall(UnitClass, u)
            local _, guild = Read(GetGuildInfo, u)
            list[#list + 1] = { name = name, class = Str(class), guild = Str(guild) }
        end
    end
    return list, true
end
Life.Members = Members

local function MateCount()
    local n = 0
    for _ in pairs(L.mates) do n = n + 1 end
    return n
end

local function AddMates(list, act, s)
    local now = time()
    local bucket = (act == "dg" or act == "raid") and "dg" or act == "bg" and "bg" or "w"
    local added = false
    for _, p in ipairs(list) do
        local m = UnpackMate(L.mates[p.name])
        if not m then m, added = { s = 0, dg = 0, bg = 0, w = 0, f = now }, true end
        m.s, m[bucket], m.l = m.s + s, m[bucket] + s, now
        m.class, m.guild = p.class or m.class, p.guild or m.guild
        L.mates[p.name] = PackMate(m)
    end
    if added then
        local here = {}
        for _, p in ipairs(list) do here[p.name] = true end
        while MateCount() > Life.MATES do
            local worst, ws
            for name, str in pairs(L.mates) do
                if not here[name] then
                    local m = UnpackMate(str)
                    local v = m and m.s or 0
                    if not ws or v < ws or (v == ws and name < worst) then worst, ws = name, v end
                end
            end
            if not worst then break end
            L.mates[worst] = nil
        end
    end
end

-- Meetings (db.life.met): separate times you met another player, friend or
-- enemy: grouped with, fought, or killed by (the killer is the enemy you were
-- fighting). Contact that goes on (a three-hour group) is one meeting; the
-- next one counts once you've been apart MEET_GAP (Joe, 2026-12-18: a
-- cooldown, not a days rule). [name] = "n,last,class,side" (side f / e).
local SIDES = { f = true, e = true }
local function UnpackMet(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    return { n = N36(p[1]) or 0, last = TN(p[2]) or 0, class = CLASSES[N36(p[3]) or 0], side = SIDES[p[4] or ""] and p[4] or nil }
end
local function PackMet(m)
    return (table.concat({ B36(m.n), TB(m.last), m.class and CLASS_N[m.class] and B36(CLASS_N[m.class]) or "", m.side or "" }, ","):gsub(",+$", ""))
end
Life.UnpackMet, Life.PackMet = UnpackMet, PackMet

function Life.Meet(name, class, side)
    name = Str(name)
    if not (L and name) then return end
    local now = time()
    local m = UnpackMet(L.met[name])
    local new = not m
    m = m or { n = 0, last = 0 }
    if now - m.last >= Life.MEET_GAP then m.n = m.n + 1 end
    m.last, m.class, m.side = now, Str(class) or m.class, side or m.side
    L.met[name] = PackMet(m)
    if new then
        local count = 0
        for _ in pairs(L.met) do count = count + 1 end
        while count > Life.MET do
            local worst, wm
            for k, str in pairs(L.met) do
                if k ~= name then
                    local x = UnpackMet(str)
                    if not wm or x.n < wm.n or (x.n == wm.n and x.last < wm.last) then worst, wm = k, x end
                end
            end
            if not worst then break end
            L.met[worst], count = nil, count - 1
        end
    end
end
function Life.Met(name) return L and UnpackMet(L.met[name]) end

-- Enemies you fought this second: Foes.lua's last target and the last
-- player seen with you targeted (both read, never changed).
local function Foemen()
    local F = ns.Foes
    if not F then return end
    local now = GetTime()
    for _, e in ipairs({ F.last or false, F.hunter or false }) do
        if e and e.full and e.at and now - e.at <= Life.GAP then Life.Meet(e.full, e.class, "e") end
    end
end

local last, carry, idleRun, sinceScan = nil, 0, 0, 0
function Life.Tick(now)
    now = now or GetTime()
    local dt = last and now - last or 0
    last = now
    if not L or dt <= 0 or dt > Life.GAP then return end
    carry = carry + dt
    local s = math.floor(carry)
    if s < 1 then return end
    carry = carry - s
    sinceScan = sinceScan + s
    if sinceScan >= Life.SCAN then sinceScan = 0 Scan() end
    local act = Activity()
    if not act then return end
    local r = Row()
    if not r then return end
    r[act] = (r[act] or 0) + s

    if act == "idle" then
        idleRun = idleRun + s
        if idleRun > (L.odd.idleMax or 0) then L.odd.idleMax = idleRun end
    else
        idleRun = 0
    end

    local ok, map = Read(C_Map and C_Map.GetBestMapForUnit, "player")
    if ok and type(map) == "number" then
        r.ln = type(r.ln) == "table" and r.ln or {}
        r.ln[map] = (r.ln[map] or 0) + s
    end

    local okM, list, grouped = pcall(Members)
    if okM and grouped then
        r.grp = (r.grp or 0) + s
        local _, mine = Read(GetGuildInfo, "player")
        mine = Str(mine)
        if mine then
            for _, p in ipairs(list) do
                if p.guild == mine then r.gld = (r.gld or 0) + s break end
            end
        end
        AddMates(list, act, s)
        for _, p in ipairs(list) do Life.Meet(p.name, p.class, "f") end
    end
    pcall(Foemen)
end

-- Life.Mate("Morgrath") -> { s, dg, bg, w, f, l, class, guild }
function Life.Mate(name) return L and UnpackMate(L.mates[name]) end

---------------------------------------------------------------- wiring

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, level)
    if not L then return end
    if event == "PLAYER_LEVEL_UP" then
        pcall(function()
            if type(level) ~= "number" or Secret(level) then return end
            Scan()
            Row(level)
            Life.Mark("lvl", level)
        end)
    elseif event == "PLAYER_LOGOUT" then
        pcall(Scan)
    end
end)
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("PLAYER_LOGOUT")

local ticking
ns.OnBind(function()
    db, gdb = ns.db, ns.gdb
    if not db then return end
    local ok, l = pcall(Store)
    L = ok and l or nil
    seen, last, carry = nil, nil, 0
    if L then pcall(Scan) pcall(Row) end
    if not ticking and C_Timer and C_Timer.NewTicker then
        ticking = true
        C_Timer.NewTicker(1, function() pcall(Life.Tick) end)
    end
end)
