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
--   db.life.rowsWas = the rows as they were before 3.10.6 mended them (Mend):
--                   only on a character whose levels had gone back and forth.
--   db.life.me    = { sex (2 male, 3 female), race, class, faction }: the
--                   client's own words for them ("NightElf", "DRUID", "Alliance")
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
--   db.life.rep   = [factionID] = packed standing with every faction the game
--                   has listed (Life.Rep(id)); db.life.repq = [questID] = packed
--                   hand-ins and what they gave (Life.RepQuest(id)). A level row's `rep`:
--                   [factionID] = { gained, lost }, absent when nothing changed.
--                   At the top level those go by week instead, in db.life.repw =
--                   [week] = packed (Life.RepWeek(week)).
--   db.life.feet  = "level.yards ...": yards on foot when each level came
--                   (Life.Feet(level)); db.life.mount = what the first mount cost
--                   (Life.FirstRide()).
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
Life.RIDDEN = 50        -- yards ridden on the ground that make a first ride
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

-- Reputation gained and lost, [factionID] = { gained, lost }: "faction.gained.lost ..."
local function PackGains(rep)
    local out = {}
    for id, x in pairs(type(rep) == "table" and rep or {}) do out[#out + 1] = B36(id) .. "." .. B36(x[1]) .. "." .. B36(x[2]) end
    table.sort(out)
    return table.concat(out, " ")
end
local function UnpackGains(s)
    local rep = {}
    for id, up, down in s:gmatch("(%w+)%.(%w*)%.(%w*)") do rep[N36(id)] = { N36(up) or 0, N36(down) or 0 } end
    return rep
end
local function AddGains(rep, id, up, down)
    local o = rep[id] or { 0, 0 }
    rep[id] = { o[1] + up, o[2] + down }
end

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
    -- 3.10 follow-up (Joe 23:01Z Dec 18): fishing seconds beside the activity,
    -- casts, and the three lands fished most ("map.secs")
    out[#out + 1] = type(r.fish) == "number" and B36(r.fish) or ""
    out[#out + 1] = type(r.casts) == "number" and B36(r.casts) or ""
    local fl = {}
    for i, x in ipairs(type(r.fishLands) == "table" and r.fishLands or {}) do fl[i] = B36(x.id) .. "." .. B36(x.s) end
    out[#out + 1] = table.concat(fl, " ")
    out[#out + 1] = PackGains(r.rep)   -- 3.10.6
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
    r.fish, r.casts = N36(p[n + 4]), N36(p[n + 5])
    if p[n + 6] and p[n + 6] ~= "" then
        r.fishLands = {}
        for id, sec in p[n + 6]:gmatch("(%w+)%.(%w+)") do r.fishLands[#r.fishLands + 1] = { id = N36(id), s = N36(sec) } end
    end
    if p[n + 7] and p[n + 7] ~= "" then r.rep = UnpackGains(p[n + 7]) end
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
    -- 3.10 follow-up: level when first and last seen, Need rolls you lost to them
    m.lv1, m.lv, m.nl = N36(p[9]), N36(p[10]), N36(p[11]) or 0
    return m
end
local function PackMate(m)
    local t = {}
    for j, k in ipairs(MATE) do t[j] = MATE_T[k] and TB(m[k]) or B36(m[k] or 0) end
    t[7] = m.class and CLASS_N[m.class] and B36(CLASS_N[m.class]) or ""
    t[8] = GuildNo(m.guild)
    t[9], t[10] = m.lv1 and B36(m.lv1) or "", m.lv and B36(m.lv) or ""
    t[11] = (m.nl or 0) > 0 and B36(m.nl) or ""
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
    -- 3.11
    for _, k in ipairs({ "camps", "runs", "who", "once", "moments", "dies", "still", "cities", "home", "lvls", "played", "gear",
        "rdeaths", "rboss", "raised", "tours" }) do
        l[k] = type(l[k]) == "table" and l[k] or {}
    end
    for _, k in ipairs({ "week", "feet", "mount" }) do l[k] = type(l[k]) == "string" and l[k] or nil end
    for _, k in ipairs({ "needs", "me", "rep", "repq", "repw" }) do l[k] = type(l[k]) == "table" and l[k] or {} end   -- 3.10.6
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

-- A row that closes keeps its three top lands (and waters).
local function TopLands(r)
    if type(r.ln) == "table" then
        local list = {}
        for id, s in pairs(r.ln) do list[#list + 1] = { id = id, s = s } end
        table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.id < b.id end)
        r.lands = {}
        for i = 1, math.min(Life.TOP_LANDS, #list) do r.lands[i] = list[i].id end
    end
    if type(r.fl) == "table" then
        local list = {}
        for id, sec in pairs(r.fl) do list[#list + 1] = { id = id, s = sec } end
        table.sort(list, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.id < b.id end)
        r.fishLands = {}
        for i = 1, math.min(Life.TOP_LANDS, #list) do r.fishLands[i] = list[i] end
    end
end
local function Close(r)
    r.t1 = time()
    TopLands(r)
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
        elseif not top and (r.mo or level < (r.lv or 0)) then
            -- Nobody loses a level. At logout, and for a moment after a loading
            -- screen, the client answers with the level you had when you logged
            -- in: a 34 closed the 35 row at the very second of a logout (Joe's Orc).
            return r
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

-- Once a character (3.10.6): before that a level read low opened a row of its
-- own, so a level could have several (15 rows for levels 33 to 37). One row
-- a level again: every second and count added up, from the first start to the
-- moment the next level began. All or nothing, and the old rows are kept.
local SUMS = { "grp", "gld", "fish", "casts" }
for _, list in ipairs({ Life.ACTS, Life.COUNTS }) do for _, k in ipairs(list) do SUMS[#SUMS + 1] = k end end
local function Sums(rows)
    local t = {}
    for _, s in ipairs(rows) do
        local r = UnpackRow(s)
        for _, k in ipairs(SUMS) do t[k] = (t[k] or 0) + (r[k] or 0) end
    end
    return t
end
local function Played(r)
    local s = 0
    for _, k in ipairs(Life.ACTS) do s = s + (r[k] or 0) end
    return s
end

-- The rows of one level, oldest first, as one open row. A closed row kept only
-- which lands, not how long: those join with no seconds, busiest row first.
local function MergeRows(list)
    local out = {}
    for _, r in ipairs(list) do
        for k, v in pairs(r) do if out[k] == nil then out[k] = v end end   -- (lv, ver, from: the first row that has them)
    end
    for _, k in ipairs(SUMS) do out[k] = nil end
    out.t0, out.t1, out.lands, out.fishLands, out.rep = nil, nil, nil, nil, nil
    out.ln, out.fl, out.order = {}, {}, {}   -- order: the lands known without seconds
    for _, r in ipairs(list) do
        out.t0 = math.min(out.t0 or r.t0, r.t0)
        out.t1 = math.max(out.t1 or 0, r.t1 or r.t0 + Played(r))
        for _, k in ipairs(SUMS) do if r[k] then out[k] = (out[k] or 0) + r[k] end end
        for id, s in pairs(type(r.ln) == "table" and r.ln or {}) do out.ln[id] = (out.ln[id] or 0) + s end
        for id, s in pairs(type(r.fl) == "table" and r.fl or {}) do out.fl[id] = (out.fl[id] or 0) + s end
        for _, x in ipairs(r.fishLands or {}) do out.fl[x.id] = (out.fl[x.id] or 0) + x.s end
        for id, x in pairs(r.rep or {}) do
            out.rep = out.rep or {}
            AddGains(out.rep, id, x[1], x[2])
        end
    end
    local by = {}
    for i, r in ipairs(list) do by[i] = { r = r, s = Played(r), i = i } end
    table.sort(by, function(a, b) if a.s ~= b.s then return a.s > b.s end return a.i < b.i end)
    for _, x in ipairs(by) do
        for _, id in ipairs(x.r.lands or {}) do
            if not out.ln[id] then out.ln[id] = 0 out.order[#out.order + 1] = id end
        end
    end
    if not next(out.fl) then out.fl = nil end
    return out
end

local function Mend()
    if L.odd.mended then return end
    local rows, last, bad = L.rows, 0, false
    for _, s in ipairs(rows) do
        local lv = (UnpackRow(s) or {}).lv
        if lv then
            if lv <= last then bad = true end
            last = math.max(last, lv)
        end
    end
    if not bad then L.odd.mended = 1 return end
    local ok, new = pcall(function()
        local by, levels, months = {}, {}, {}
        for _, s in ipairs(rows) do
            local r = UnpackRow(s)
            if r.lv then
                if not by[r.lv] then by[r.lv] = {} levels[#levels + 1] = r.lv end
                table.insert(by[r.lv], r)
            else months[#months + 1] = s end
        end
        table.sort(levels)
        local out = {}
        for i, lv in ipairs(levels) do
            local list = by[lv]
            local open = i == #levels and #months == 0
            local after = by[levels[i + 1]] or months[1] and { UnpackRow(months[1]) }
            local r = #list > 1 and MergeRows(list) or list[1]
            if open then
                -- (the row still going, even when a low read had closed it)
                if r == list[1] and type(r.ln) ~= "table" then r = MergeRows(list) end
                r.t1, r.order = nil, nil
                out[i] = r
            else
                if not r.t1 then r.t1 = r.t0 + Played(r) end
                -- it ended when the next level began, whatever a stray row says
                for _, x in ipairs(after or {}) do r.t1 = math.max(r.t0, math.min(r.t1, x.t0)) end
                TopLands(r)
                -- lands with seconds first, then the closed rows' in their order
                if r.order and #r.order > 0 then
                    local lands = {}
                    for _, id in ipairs(r.lands) do if r.ln[id] > 0 then lands[#lands + 1] = id end end
                    for _, id in ipairs(r.order) do if #lands < Life.TOP_LANDS then lands[#lands + 1] = id end end
                    r.lands = lands
                end
                out[i] = PackRow(r)
            end
        end
        for _, s in ipairs(months) do out[#out + 1] = s end
        local a, b = Sums(rows), Sums(out)
        for _, k in ipairs(SUMS) do if a[k] ~= b[k] then error("a sum changed: " .. k) end end
        return out
    end)
    if not ok then
        if ns.Debug then ns.Debug("Life rows: " .. tostring(new)) end
        return
    end
    L.rowsWas, L.rows, L.odd.mended = rows, new, 1
end
Life.Mend = Mend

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

local seen -- the totals at the last look (memory only: set at each login)

-- Deeds' record of this character's dungeons.
local function Record()
    local key = ns.myFull or ns.myName
    local R = key and gdb and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    return type(R) == "table" and type(R.dg) == "table" and R.dg or {}, R
end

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
    local dungeons, R = Record()
    for id, d in pairs(dungeons) do
        if not (ns.Deeds and ns.Deeds.IsRaid and ns.Deeds.IsRaid(id)) then t.runs = t.runs + (d.runs or 0) end
        t.dg[id] = { runs = d.runs or 0, clear = d.cleared or d.best ~= nil, name = d.name, log = type(d.log) == "table" and d.log or nil }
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
Life.Totals = function() if db then return Totals() end end   -- 3.10: Mugs.lua's rungs read the same counts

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
                    if not c.got then
                        Life.Moment("chase", table.concat({ B36(item), B36(d.runs), B36(c.lost), B36(c.seen) }, ","))
                    end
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

---------------------------------------------------------------- 3.11: story details

-- What a life story needs that the other stores let roll off (Joe approved
-- the seven hooks 2026-12-18 21:14Z; "keep all, for good" 21:18Z). Audit:
-- chronicle-400/tracking-audit.md. All of it packed, nothing drawn.
--   db.life.camps  every closed campaign, one line each (Life.Camp(i)), kept
--                  for good: db.campaigns keeps only the last 30
--   db.runs        (db.life.runs) every finished dungeon run, one line each
--                  (Life.Run(i)), for good: Deeds keeps 10 per dungeon
--                  Both are chunks of CHUNK lines joined by ";", so a year of
--                  them costs bytes, not a saved-file line each.
--   db.life.who    names of players on two or more of your runs, chunked
--                  like runs (a run keeps their numbers); db.life.once = [name] = run number
--                  of a stranger's first run, cap ONCE: on a second run the
--                  name joins who and that first run is filled in.
--   db.life.moments "t|kind|map|data", cap MOMENTS, like marks: evidence
--                  frozen when it happens (chase won, near roll, grudge
--                  settled, slain after a kill, first ride).
--   db.life.needs  3.10.6: every Need roll you made in a dungeon or raid, oldest
--                  first, chunked like runs: "t,dungeon,item,w or l,roll"
--                  (Life.Need(i); no w or l = never seen how it ended). Your
--                  own runs' rolls carry the run's start, the Dungeon
--                  Journal's (Life.TakeJournal) the moment itself.
--   db.life.was    runs, who, once and needs as they were before older runs
--                  joined them (TakeRuns)
--   db.life.week   168 numbers, seconds played by hour of the week (Monday
--                  0:00 first, your clock)
--   db.life.dies   [cause] = n: pvp beast fall drown fatigue other dg bg raid
--   db.life.still  [mapID] = AFK seconds while resting (towns, inns), cap 40
--   db.life.cities [mapID] = arrivals in a capital
--   db.life.home   { "t|place" } each time the hearthstone's home changed
--   db.life.lvls   [level] = "t,map,subzone,source" (k<creature> q<questID> o)
--   db.life.played { "t,total" } each time you typed /played (cap 100; never
--                  asked for: the 3.10 popup lesson)
--   db.life.gear   [slot] = "id.dg.lv.t;..." each upgrade Deeds saw you keep,
--                  oldest first, cap GEAR per slot (off = the next one's on)
--   3.10 follow-up (Joe 23:01Z Dec 18, six more hooks): rows add fishing
--                  seconds, casts and the three lands fished most; mates
--                  add level when first and last seen and Need rolls you lost
--                  to them; lvls add your copper; runs add when you died
--                  ("secs:cause" from the door) and when the first boss fell
--                  (db.life.rdeaths / rboss wait for the run, a day at most);
--                  db.life.raised [name] = "n,last": resurrections you cast
--                  (SENT names the target, SUCCEEDED confirms), cap 100
--   db.life.tours  3.10.1: [campaign start] = its tour line (Path.Tour), for
--                  good, for the world tour; "" when it had no way to draw.
--                  db.life.camps lines end with lv0 and lv1 (level at the
--                  campaign's start and end; older lines have neither)
--   db.life.odd    + foot / ride (yards on foot and mounted), hearth,
--                  townIdle, idleMap / idleSub (where the longest AFK was),
--                  gearT (the newest gear deed read)
Life.CHUNK, Life.ONCE, Life.MOMENTS, Life.GEAR, Life.STILL, Life.PLAYED = 50, 200, 300, 20, 40, 50
Life.TOURS_A_LOOK = 5
Life.CAPITALS = { [1453] = true, [1455] = true, [1457] = true, [1454] = true, [1456] = true, [1458] = true }
Life.CAUSES = { "pvp", "beast", "fall", "drown", "fatigue", "other", "dg", "bg", "raid" }

local function Clean(s) return (tostring(s or ""):gsub("[|;,%.:]", "")) end

-- Chunked lists: { "a;b;c", "d;e" }, CHUNK lines a chunk.
local function Push(list, line)
    local n = #list
    local last = list[n]
    if type(last) == "string" and select(2, last:gsub(";", "")) + 1 < Life.CHUNK then
        list[n] = last .. ";" .. line
    else
        list[n + 1] = line
    end
    return Life.Count(list)
end
function Life.Count(list)
    local n = 0
    for _, c in ipairs(list or {}) do n = n + select(2, c:gsub(";", "")) + 1 end
    return n
end
local function Line(list, i)
    for _, c in ipairs(list or {}) do
        local k = select(2, c:gsub(";", "")) + 1
        if i <= k then return (Split(c, ";"))[i] end
        i = i - k
    end
end
local function SetLine(list, i, line)
    for ci, c in ipairs(list) do
        local parts, k = Split(c, ";")
        if i <= k then parts[i] = line list[ci] = table.concat(parts, ";") return end
        i = i - k
    end
end
Life.Push, Life.Line = Push, Line

-- Moments: like marks, own list. Over the cap the biggest kind loses its newest.
function Life.Moment(kind, data, map)
    if not L then return end
    if type(map) ~= "number" then
        local ok, v = Read(C_Map and C_Map.GetBestMapForUnit, "player")
        map = ok and type(v) == "number" and v or nil
    end
    local list = L.moments
    list[#list + 1] = ("%s|%s|%s|%s"):format(TB(time()), kind, map and B36(map) or "", (tostring(data or ""):gsub("|", "")))
    if #list > Life.MOMENTS then
        local by, worst = {}, nil
        for i, m in ipairs(list) do
            local k = m:match("^%w*|([^|]*)|") or ""
            by[k] = by[k] or {}
            by[k][#by[k] + 1] = i
        end
        for _, l in pairs(by) do if not worst or #l > #worst then worst = l end end
        table.remove(list, worst[#worst])
    end
end
function Life.ReadMoment(i)
    local m = L and L.moments[i]
    if type(m) ~= "string" then return nil end
    local t, k, z, s = m:match("^(%w*)|([^|]*)|([^|]*)|(.*)$")
    return { t = TN(t), k = k, z = N36(z), s = s ~= "" and s or nil }
end

-- A campaign: start, played, kills, deaths, best, yards, sightings, avenged,
-- grudges, mobs, quests, gold, runs, lvls, top 3 lands "map.k.d", and who
-- ended your best streak.
local CAMP = { "start", "played", "kills", "deaths", "best", "yards", "sightings", "avenged", "grudges",
    "mobs", "quests", "gold", "runs", "lvls" }
Life.CAMP = CAMP
local function PackCamp(c)
    local out, pve = {}, type(c.pve) == "table" and c.pve or {}
    for i, k in ipairs(CAMP) do
        local v = c[k]
        if v == nil then v = pve[k] end
        out[i] = k == "start" and TB(v) or type(v) == "number" and B36(v) or ""
    end
    local lands = {}
    for id, z in pairs(type(c.zones) == "table" and c.zones or {}) do
        if type(id) == "number" and type(z) == "table" and ((z.k or 0) + (z.d or 0)) > 0 then
            lands[#lands + 1] = { id = id, k = z.k or 0, d = z.d or 0 }
        end
    end
    table.sort(lands, function(a, b)
        if a.k + a.d ~= b.k + b.d then return a.k + a.d > b.k + b.d end
        return a.id < b.id
    end)
    local z = {}
    for i = 1, math.min(Life.TOP_LANDS, #lands) do z[i] = B36(lands[i].id) .. "." .. B36(lands[i].k) .. "." .. B36(lands[i].d) end
    out[#out + 1] = table.concat(z, " ")
    out[#out + 1] = Str(c.bestBy) and Clean(c.bestBy) or ""
    -- 3.10.1: level at the start and the end (older lines stop before these)
    out[#out + 1] = type(c.lv0) == "number" and B36(c.lv0) or ""
    out[#out + 1] = type(c.lv1) == "number" and B36(c.lv1) or ""
    return (table.concat(out, ","):gsub(",+$", ""))
end
local function UnpackCamp(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local c = {}
    for i, k in ipairs(CAMP) do c[k] = k == "start" and TN(p[i]) or N36(p[i]) or 0 end
    c.lands = {}
    for a, k, d in (p[#CAMP + 1] or ""):gmatch("(%w+)%.(%w*)%.(%w*)") do
        c.lands[#c.lands + 1] = { id = N36(a), k = N36(k) or 0, d = N36(d) or 0 }
    end
    c.bestBy = p[#CAMP + 2] ~= "" and p[#CAMP + 2] or nil
    c.lv0, c.lv1 = N36(p[#CAMP + 3]), N36(p[#CAMP + 4])
    return c
end
Life.PackCamp, Life.UnpackCamp = PackCamp, UnpackCamp
function Life.Camp(i) return L and UnpackCamp(Line(L.camps, i)) end

-- Closed campaigns not summed up yet (db.campaigns is newest first).
local function Camps()
    local list = type(db.campaigns) == "table" and db.campaigns or {}
    local since = L.odd.campT or 0
    local new = {}
    for _, c in ipairs(list) do
        if type(c) == "table" and type(c.start) == "number" and c.start > since then new[#new + 1] = c end
    end
    for i = #new, 1, -1 do
        Push(L.camps, PackCamp(new[i]))
        L.odd.campT = math.max(L.odd.campT or 0, new[i].start)
    end
    -- 3.10.1: each kept campaign's tour line, once (the first look fills in
    -- the ones 3.10.0 already summed up, a few a look). "" = no way to draw.
    local made = 0
    for _, c in ipairs(list) do
        if made >= Life.TOURS_A_LOOK then break end
        if type(c) == "table" and type(c.start) == "number" and L.tours[c.start] == nil and c ~= db.campaign then
            made = made + 1
            local ok, line = pcall(ns.Path.Tour, c)
            L.tours[c.start] = ok and line or ""
        end
    end
end
Life.Camps = Camps
function Life.Tour(start) local s = L and L.tours[start] return s ~= "" and s or nil end

-- A run: t, dungeon, len, door, clear, wipes, deaths, kills, gold, bosses,
-- party ("3.17+2": numbers in who, plus strangers), items won, feats.
local RUN = { "t", "dg", "len", "door", "clear", "wipes", "deaths", "kills", "gold", "bosses" }
Life.RUN = RUN
local whoIdx -- [name] = number, built from db.life.who at first use
local function WhoNo(name)
    if not whoIdx then
        whoIdx = {}
        local i = 0
        for _, c in ipairs(L.who) do
            for n in (c .. ";"):gmatch("([^;]*);") do i = i + 1 whoIdx[n] = i end
        end
    end
    return whoIdx[name]
end
function Life.Who(n) return L and Line(L.who, n) end
local function Party(party, serial)
    local nums, strangers = {}, 0
    for _, p in ipairs(type(party) == "table" and party or {}) do
        local name = type(p) == "table" and Str(p.name)
        if name then
            local n = WhoNo(name)
            if not n and L.once[name] then
                -- the second run together: a name from now on, and the first run filled in
                n = Push(L.who, Clean(name))
                whoIdx[name] = n
                local first = tonumber(L.once[name])
                L.once[name] = nil
                local old = first and Line(L.runs, first)
                if old then
                    local f = Split(old, ",")
                    local pt = f[#RUN + 1] or ""
                    local ids, plus = pt:match("^([^+]*)%+?(%w*)$")
                    local more = (N36(plus) or 0) - 1
                    ids = (ids or "") == "" and B36(n) or (ids .. "." .. B36(n))
                    f[#RUN + 1] = ids .. (more > 0 and ("+" .. B36(more)) or "")
                    SetLine(L.runs, first, (table.concat(f, ","):gsub(",+$", "")))
                end
            end
            if n then
                nums[#nums + 1] = B36(n)
            else
                strangers = strangers + 1
                L.once[name] = serial
            end
        end
    end
    -- strangers: the oldest first runs go past the cap
    while true do
        local count, oldest, on = 0, nil, nil
        for name, s in pairs(L.once) do
            count = count + 1
            if not on or s < on or (s == on and name < oldest) then oldest, on = name, s end
        end
        if count <= Life.ONCE then break end
        L.once[oldest] = nil
    end
    return table.concat(nums, ".") .. (strangers > 0 and ("+" .. B36(strangers)) or "")
end
local function Half(id, bosses)
    local DL = ns.DungeonLore
    if not (DL and DL.HALVES and DL.HALVES[id] and type(bosses) == "table" and #bosses > 0) then return "" end
    return B36(DL.RunHalf(id, bosses))
end
local function PackRun(id, e, serial, xp)
    local out = {}
    for i, k in ipairs(RUN) do
        local v
        if k == "t" then v = TB(e.t)
        elseif k == "dg" then v = B36(id)
        elseif k == "clear" then v = e.clear and "1" or ""
        elseif k == "bosses" then v = B36(type(e.bosses) == "table" and #e.bosses or 0)
        else v = type(e[k]) == "number" and B36(e[k]) or "" end
        out[i] = v
    end
    out[#out + 1] = Party(e.party, serial)
    local won = {}
    for _, d in ipairs(type(e.drops) == "table" and e.drops or {}) do
        local item = d.me and ItemId(d.item)
        if item then won[#won + 1] = B36(item) end
    end
    out[#out + 1] = table.concat(won, ".")
    out[#out + 1] = type(e.feats) == "table" and #e.feats > 0 and B36(#e.feats) or ""
    -- 3.10 follow-up: when you died ("secs:cause", from the door) and when
    -- the first boss fell, so "died before the first boss" can be told
    local stop = e.t and e.t + math.max(e.door or 0, e.len or 0) + 120
    local function Within(list, fmt)
        local out2 = {}
        for _, x in ipairs(list) do
            local t = N36(x:match("^(%w+)"))
            if t and e.t and t >= e.t and t <= stop then out2[#out2 + 1] = fmt(t - e.t, x) end
        end
        return table.concat(out2, ".")
    end
    out[#out + 1] = Within(L.rdeaths, function(off, x) return B36(off) .. ":" .. (x:match(":(%a*)$") or "") end)
    -- only the first boss: enough for "before the first boss", and runs stay small
    out[#out + 1] = (Within(L.rboss, function(off) return B36(off) end):match("^(%w+)")) or ""
    -- 3.10.6: j = from the Dungeon Journal (no wipes, deaths' times or loot
    -- known), x = it gave experience (you were still levelling); and which half of a dungeon that is two (1 the Lower Spire, 2 the Upper)
    out[#out + 1] = (e.journal and "j" or "") .. (xp and "x" or "")
    out[#out + 1] = Half(id, e.bosses)
    return (table.concat(out, ","):gsub(",+$", ""))
end
local function UnpackRun(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local r = {}
    for i, k in ipairs(RUN) do r[k] = k == "t" and TN(p[i]) or N36(p[i]) or 0 end
    r.clear = r.clear == 1
    r.party, r.strangers = {}, 0
    local ids, plus = (p[#RUN + 1] or ""):match("^([^+]*)%+?(%w*)$")
    for n in (ids or ""):gmatch("%w+") do r.party[#r.party + 1] = L and Line(L.who, N36(n)) end
    r.strangers = N36(plus) or 0
    r.won = {}
    for n in (p[#RUN + 2] or ""):gmatch("%w+") do r.won[#r.won + 1] = N36(n) end
    r.feats = N36(p[#RUN + 3]) or 0
    r.died, r.felled = {}, {}
    for off, c in (p[#RUN + 4] or ""):gmatch("(%w+):(%a*)") do r.died[#r.died + 1] = { at = N36(off) or 0, cause = c ~= "" and c or nil } end
    for off in (p[#RUN + 5] or ""):gmatch("%w+") do r.felled[#r.felled + 1] = N36(off) end
    local how = p[#RUN + 6] or ""
    r.journal, r.xp = how:find("j", 1, true) and true or nil, how:find("x", 1, true) and true or nil
    r.half = N36(p[#RUN + 7])
    return r
end
Life.UnpackRun = UnpackRun
function Life.Runs() return L and Life.Count(L.runs) or 0 end
function Life.Run(i) return L and UnpackRun(Line(L.runs, i)) end
-- Every run with a boss and who was on it, oldest first, for the Dungeons
-- tab: Deeds keeps the parties of ten runs a dungeon, these are all of them
-- (a stranger met on one run only has no name here). Read once per run added.
local company, companyOf, companyN
function Life.Company()
    if not L then return {} end
    local n = Life.Count(L.runs)
    if companyOf == L.runs and companyN == n then return company end
    company, companyOf, companyN = {}, L.runs, n
    for _, c in ipairs(L.runs) do
        for _, s in ipairs((Split(c, ";"))) do
            local r = UnpackRun(s)
            if r and r.bosses > 0 then
                company[#company + 1] = { t = r.t, stop = r.t + math.max(r.door, r.len), dg = r.dg, half = r.half, party = r.party }
            end
        end
    end
    return company
end

-- Near rolls: lost a Need roll by two or less, or won one by two or less.
local function NearRolls(e)
    for _, d in ipairs(type(e.drops) == "table" and e.drops or {}) do
        local item = ItemId(d.item)
        local mine, theirs = tonumber(d.roll), tonumber(d.wroll)
        if item and d.kind == "need" and mine and not d.me then
            -- every Need roll lost to a companion, near or not
            local who = Str(d.winner)
            local m = who and L.mates[who] and UnpackMate(L.mates[who])
            if m then m.nl = (m.nl or 0) + 1 L.mates[who] = PackMate(m) end
        end
        if item and d.kind == "need" and mine then
            if not d.me and theirs and theirs >= mine and theirs - mine <= 2 then
                Life.Moment("nearlost", table.concat({ B36(item), B36(mine), B36(theirs), Clean(Str(d.winner)) }, ","))
            elseif d.me then
                local second
                for _, a in ipairs(type(d.all) == "table" and d.all or {}) do
                    local _, _, r = strsplit(";", tostring(a))
                    r = tonumber(r)
                    if r and r < mine and (not second or r > second) then second = r end
                end
                if second and mine - second <= 2 then
                    Life.Moment("nearwon", table.concat({ B36(item), B36(mine), B36(second) }, ","))
                end
            end
        end
    end
end

-- Need rolls, kept for good (db.life.needs).
local function PackNeed(n)
    return (table.concat({ TB(n.t), B36(n.dg), B36(n.id), n.won and "w" or n.won == false and "l" or "", n.roll and B36(n.roll) or "" }, ",")
        :gsub(",+$", ""))
end
local function UnpackNeed(s)
    if type(s) ~= "string" then return nil end
    local p = Split(s, ",")
    local won
    if p[4] == "w" then won = true elseif p[4] == "l" then won = false end
    return { t = TN(p[1]) or 0, dg = N36(p[2]) or 0, id = N36(p[3]) or 0, won = won, roll = N36(p[5]) }
end
Life.PackNeed, Life.UnpackNeed = PackNeed, UnpackNeed
function Life.Needs() return L and Life.Count(L.needs) or 0 end
function Life.Need(i) return L and UnpackNeed(Line(L.needs, i)) end
local function RunNeeds(id, e)
    local out = {}
    for _, d in ipairs(type(e.drops) == "table" and e.drops or {}) do
        local item = d.kind == "need" and ItemId(d.item)
        if item then
            local won
            if d.me then won = true elseif Str(d.winner) then won = false end
            out[#out + 1] = { t = e.t, dg = id, id = item, won = won, roll = tonumber(d.roll) }
        end
    end
    return out
end

-- A run Deeds just logged: kept for good, with its near rolls.
local function KeepRun(id, e)
    local serial = Life.Count(L.runs) + 1
    local r = Open()
    Push(L.runs, PackRun(id, e, serial, r and r.lv))   -- (a row with a level: still levelling)
    pcall(function() for _, n in ipairs(RunNeeds(id, e)) do Push(L.needs, PackNeed(n)) end end)
    pcall(NearRolls, e)
end
Life.KeepRun = KeepRun

-- Older runs and Need rolls (3.10.6), once a character from each of two places:
--   Deeds   the runs it still has that Life never took: until 3.10.6 Life
--           asked at its first login before your full name was known, and got
--           none; and the Need rolls in them
--   the Forever Dungeon Journal (OldJournal.lua): 3.10.5 gave its runs to
--           Deeds, which keeps ten a dungeon, so Life only heard of those ten
-- Runs go in by date. db.life.once points at runs by number, so its numbers
-- move with them. All or nothing, and what was there is kept (db.life.was).
local TAKEN = { "runs", "who", "once", "needs" }
local function Lines(list)
    local out = {}
    for _, c in ipairs(list) do for _, s in ipairs((Split(c, ";"))) do out[#out + 1] = s end end
    return out
end
local function Copy(t)
    local out = {}
    for k, v in pairs(t) do out[k] = v end
    return out
end
local function ByTime(a, b) if a.t ~= b.t then return a.t < b.t end return a.i < b.i end

-- list: { dg, e = the run as Deeds logs one, xp = it gave experience }. Returns how many were new, and
-- whether anything changed.
local function TakeRuns(list)
    local all, had, added, changed = {}, {}, 0, false
    for i, s in ipairs(Lines(L.runs)) do
        local r = UnpackRun(s)
        -- (one run twice: 3.10.5's journal import made Life take its newest again)
        local tag = table.concat({ r.t, r.dg, r.len, r.door, r.kills, r.gold }, ",")
        if had[tag] then
            table.insert(had[tag].was, i)
            changed = true
        else
            had[tag] = { t = r.t, dg = r.dg, stop = r.t + math.max(r.door, r.len), door = r.door, line = s, was = { i }, i = i }
            all[#all + 1] = had[tag]
        end
    end
    local own = #all
    for _, c in ipairs(list) do
        local e, known = c.e, nil
        local stop = e.t + math.max(e.door or 0, e.len or 0)
        for i = 1, own do
            local x = all[i]
            -- the middle of one falls inside the other (Life's times are to the minute)
            local a, b = (x.t + x.stop) / 2, (e.t + stop) / 2
            if x.dg == c.dg and ((a >= e.t and a <= stop) or (b >= x.t and b <= x.stop + 60)) then known = x break end
        end
        if known then
            local f = Split(known.line, ",")
            for i = 1, #RUN + 7 do f[i] = f[i] or "" end
            if f[#RUN + 7] == "" then f[#RUN + 7] = Half(c.dg, e.bosses) end
            local how = f[#RUN + 6]
            local j = how:find("j", 1, true) or e.journal and TB(known.t) == TB(e.t) and known.door == e.door
            f[#RUN + 6] = (j and "j" or "") .. ((c.xp or how:find("x", 1, true)) and "x" or "")
            local line = (table.concat(f, ","):gsub(",+$", ""))
            if line ~= known.line then known.line, changed = line, true end
        else
            all[#all + 1] = { t = e.t, dg = c.dg, i = #all + 1, was = {}, new = e, xp = c.xp }
            added, changed = added + 1, true
        end
    end
    if not changed then return 0, false end
    table.sort(all, ByTime)
    L.runs, whoIdx = {}, nil
    local moved = {}
    for serial, x in ipairs(all) do
        for _, i in ipairs(x.was) do moved[i] = serial end
        local e = x.new
        if e then
            -- its party is written once every run has its number
            local bare = Copy(e)
            bare.party = nil
            x.line = PackRun(x.dg, bare, serial, x.xp)
        end
        Push(L.runs, x.line)
    end
    for name, s in pairs(L.once) do L.once[name] = moved[s] or 0 end
    for serial, x in ipairs(all) do
        if x.new then
            local party, twice = {}, {}
            for _, p in ipairs(type(x.new.party) == "table" and x.new.party or {}) do
                if type(p) == "table" and p.name and not twice[p.name] then twice[p.name] = true party[#party + 1] = p end
            end
            local who = Party(party, serial)
            local f = Split(Line(L.runs, serial), ",")
            for i = 1, #RUN + 1 do f[i] = f[i] or "" end
            f[#RUN + 1] = who
            SetLine(L.runs, serial, (table.concat(f, ","):gsub(",+$", "")))
        end
    end
    return added, true
end

-- Both may have seen a roll: Warpath's carries its run's start, the journal's
-- the moment itself, which is the better one.
local function TakeNeeds(list)
    local all, used, added = {}, {}, 0
    for i, s in ipairs(Lines(L.needs)) do
        local n = UnpackNeed(s)
        n.i = i
        all[i] = n
    end
    for _, sameItem in ipairs({ true, false }) do   -- (the same number rolled will do when the item reads another way)
        for _, n in ipairs(all) do
            for j, x in ipairs(list) do
                if not n.met and not used[j] and x.dg == n.dg and x.t >= n.t - 60 and x.t <= n.t + 4 * 3600
                    and (sameItem and x.id == n.id and (x.roll == nil or n.roll == nil or x.roll == n.roll)
                        or not sameItem and x.roll ~= nil and x.roll == n.roll and x.won == n.won) then
                    used[j], n.met, n.t, n.id = true, true, x.t, x.id
                    if n.won == nil then n.won = x.won end
                end
            end
        end
    end
    for j, x in ipairs(list) do
        if not used[j] then
            added = added + 1
            all[#all + 1] = { t = x.t, dg = x.dg, id = x.id, won = x.won, roll = x.roll, i = #all + 1 }
        end
    end
    table.sort(all, ByTime)
    L.needs = {}
    for _, n in ipairs(all) do Push(L.needs, PackNeed(n)) end
    return added
end

local function Take(from, runs, needs)
    local was = {}
    for _, k in ipairs(TAKEN) do was[k] = Copy(L[k]) end
    local changed
    local ok, a, b = pcall(function()
        local n
        n, changed = TakeRuns(runs)
        return n, TakeNeeds(needs)
    end)
    if not ok then
        for _, k in ipairs(TAKEN) do L[k] = was[k] end
        whoIdx = nil
        if ns.Debug then ns.Debug("Life, old runs: " .. tostring(a)) end
        return
    end
    if changed then L.was = type(L.was) == "table" and L.was or was end
    L.odd[from] = a .. "," .. b   -- how many runs and rolls it brought
end

local function TakeDeeds()
    if L.odd.oldDeeds then return end
    local runs, needs = {}, {}
    for id, d in pairs((Record())) do
        for _, e in ipairs(type(d) == "table" and type(d.log) == "table" and d.log or {}) do
            if type(e) == "table" and type(e.t) == "number" then
                -- (an estimated run was pieced together later: the journal knows it better)
                if not e.estimated then runs[#runs + 1] = { dg = id, e = e } end
                for _, n in ipairs(RunNeeds(id, e)) do needs[#needs + 1] = n end
            end
        end
    end
    Take("oldDeeds", runs, needs)
end

-- Deeds calls this at each login, right after its own TakeJournal: what that
-- added to the counters was played long ago, so it isn't growth.
function Life.TakeJournal()
    if not (L and db) then return end
    if seen then
        local ok, now = pcall(Totals)
        if ok then seen = now end
    end
    if L.odd.oldJournal or not ns.OldJournal then return end
    local list = ns.OldJournal.Read()
    if not list then return end
    -- a run Warpath hasn't filed yet (still open, or held) comes from Deeds when it has
    local function Coming(dg, t)
        for _, r in ipairs({ type(db.run) == "table" and db.run or {}, unpack(type(db.runsHeld) == "table" and db.runsHeld or {}) }) do
            if r.id == dg and type(r.t) == "number" and t >= r.t and t <= (r.stop or math.huge) then return true end
        end
    end
    local runs, needs = {}, {}
    for _, n in ipairs(ns.OldJournal.Needs()) do if not Coming(n.dg, n.t) then needs[#needs + 1] = n end end
    for _, r in ipairs(list) do
        -- (raids and peeks are left out, as in Deeds)
        if not Coming(r.id, r.stop) and not ns.Deeds.IsRaid(r.id) and (#r.bosses > 0 or r.stop - r.go - r.outSecs >= 600) then
            local names, len = {}, ns.Deeds.Clocked(r)
            for i, b in ipairs(r.bosses) do names[i] = b.name end
            local ok, feats = pcall(ns.DungeonLore.Earned, r.id,
                { t = r.go - 300, len = len, bosses = r.bosses, deaths = r.deaths, wipes = 0 }, { name = r.name })
            runs[#runs + 1] = { dg = r.id, xp = r.xp, e = { t = r.go, len = len, door = r.stop - r.go, clear = r.clear, deaths = r.deaths,
                kills = r.kills, gold = r.gold + r.goods, bosses = names, party = r.party, feats = ok and feats or nil, journal = true } }
        end
    end
    Take("oldJournal", runs, needs)
end

-- Gear Deeds saw you keep (its "gear" deeds, newest last; they come in the
-- order you put them on, as each waits the same 30 played minutes).
local function Gear()
    local deeds = type(db.deeds) == "table" and db.deeds or {}
    local since = L.odd.gearT or 0
    local first = #deeds + 1
    for i = #deeds, 1, -1 do
        local d = deeds[i]
        if type(d) == "table" and type(d.t) == "number" and d.t <= since - 7200 then break end
        first = i
    end
    local _, lv = Read(UnitLevel, "player")
    for i = first, #deeds do
        local d = deeds[i]
        if type(d) == "table" and d.k == "gear" and type(d.t) == "number" and d.t > since
            and type(d.slot) == "number" and type(d.id) == "number" then
            local list = Split(L.gear[d.slot] or "", ";")
            if list[1] == "" then table.remove(list, 1) end
            list[#list + 1] = table.concat({ B36(d.id), B36(d.dg or 0), B36(type(lv) == "number" and lv or 0), TB(d.t) }, ".")
            while #list > Life.GEAR do table.remove(list, 1) end
            L.gear[d.slot] = table.concat(list, ";")
            L.odd.gearT = math.max(L.odd.gearT or 0, d.t)
        end
    end
end
Life.Gear = Gear
-- Life.GearList(slot) -> { { id, dg, lv, t }, ... } oldest first
function Life.GearList(slot)
    local out = {}
    for s in ((L and L.gear[slot]) or ""):gmatch("[^;]+") do
        local id, dg, lv, t = s:match("^(%w*)%.(%w*)%.(%w*)%.(%w*)$")
        out[#out + 1] = { id = N36(id), dg = N36(dg), lv = N36(lv), t = TN(t) }
    end
    return out
end

-- Grudges settled: each one frozen (name, settled, kills, deaths).
local function Settled(was, now)
    for name, n in pairs(now.kos) do
        if (n or 0) > (was.kos[name] or 0) then
            local r = gdb.kos[name]
            Life.Moment("settled", table.concat({ Clean(name), B36(n), B36(type(r) == "table" and r.kills or 0),
                B36(type(r) == "table" and r.deaths or 0) }, ","))
        end
    end
end

-- Hearthstone home: every change, with when.
local function Home()
    local ok, place = Read(GetBindLocation)
    place = ok and Str(place)
    if not place then return end
    local last = L.home[#L.home]
    if last and last:match("|(.*)$") == place then return end
    L.home[#L.home + 1] = TB(time()) .. "|" .. Clean(place)
    while #L.home > 50 do table.remove(L.home, 1) end
end
Life.Home = Home

-- Seconds by hour of the week, kept in memory and written as one string.
local week
local function Week()
    if week then return week end
    week = {}
    local p = Split(L.week or "", ",")
    for i = 1, 168 do week[i] = N36(p[i]) or 0 end
    return week
end
local function SaveWeek()
    if not week then return end
    local out = {}
    for i = 1, 168 do out[i] = B36(week[i]) end
    L.week = (table.concat(out, ","):gsub(",+$", ""))
end
function Life.Week() return Week() end
local function HourOfWeek()
    local t = date("*t")
    if type(t) ~= "table" or not t.wday then return nil end
    return ((t.wday + 5) % 7) * 24 + t.hour + 1 -- Monday 0:00 = 1
end

-- The things a second adds beside its activity.
local lastMap, lastYards, lastKill, lastXP, lastQuest, wasDead, inCity
local fishing -- GetTime() a fishing channel began (nil when not fishing)
local function StoryTick(act, s, map)
    local h = HourOfWeek()
    if h then local w = Week() w[h] = w[h] + s end

    -- fishing: beside the activity, like group time (a channel lasts 30 s)
    if fishing and GetTime() - fishing > 35 then fishing = nil end
    local r = fishing and Open()
    if r then
        r.fish = (r.fish or 0) + s
        if map then
            r.fl = type(r.fl) == "table" and r.fl or {}
            r.fl[map] = (r.fl[map] or 0) + s
        end
    end

    local okR, resting = Read(IsResting)
    if act == "idle" and okR and resting then
        L.odd.townIdle = (L.odd.townIdle or 0) + s
        if map then
            local n = 0
            for _ in pairs(L.still) do n = n + 1 end
            if L.still[map] or n < Life.STILL then L.still[map] = (L.still[map] or 0) + s end
        end
    end

    -- dying: by cause outdoors (Life.Died, from Record), by place inside
    local dead = act == "dead"
    if dead and wasDead == false then
        local okI, inside, kind = pcall(IsInInstance)
        if okI and inside and not Secret(kind) then
            local k = (kind == "pvp" or kind == "arena") and "bg" or kind == "raid" and "raid" or "dg"
            L.dies[k] = (L.dies[k] or 0) + 1
        end
    end
    wasDead = dead

    -- city arrivals
    if map and map ~= lastMap then
        -- where you logged in isn't an arrival
        if lastMap and Life.CAPITALS[map] and not inCity then L.cities[map] = (L.cities[map] or 0) + 1 end
        inCity = Life.CAPITALS[map] or false
        lastMap = map
    end

    -- on foot or riding: Record's own yard count, split by mount
    local okM, mounted = Read(IsMounted)
    mounted = okM and mounted and true or false
    local yards = type(db.yards) == "number" and db.yards or nil
    if yards and lastYards and yards > lastYards and not dead and act ~= "air" then
        local k = mounted and "ride" or "foot"
        L.odd[k] = math.floor((L.odd[k] or 0) + (yards - lastYards) + 0.5)
    end
    lastYards = yards
    -- the first ride: ground really covered, since a flight counts as mounted too
    -- (3.10.6: Joe's Orc had a "first ride" at 34, on a wind rider)
    if mounted and act ~= "air" and not L.odd.mount1 and (L.odd.ride or 0) >= Life.RIDDEN then
        L.odd.mount1 = TB(time())
        local _, lv = Read(UnitLevel, "player")
        local _, money = Read(GetMoney)
        Life.Moment("ride1", table.concat({ B36(type(lv) == "number" and lv or 0),
            B36(type(money) == "number" and money or 0), B36(L.odd.foot or 0) }, ","), map)
        pcall(Life.Bought)
    end
end

-- Record.lua tells Life of each outdoor death (its death mark m: pvp, kf,
-- cause, how). A player kill keeps the last creature you killed before it.
function Life.Died(m)
    if ns.Mugs and ns.Mugs.Died then pcall(ns.Mugs.Died, m) end   -- 3.10: who killed you, for "avenged"
    if not (L and type(m) == "table") then return end
    local cause = m.pvp and "pvp" or (m.how == "fall" or m.how == "drown" or m.how == "fatigue") and m.how
        or m.how == "beast" and "beast" or "other"
    L.dies[cause] = (L.dies[cause] or 0) + 1
    if cause == "pvp" and lastKill and GetTime() - lastKill.at <= 300 then
        Life.Moment("slain", table.concat({ Clean(lastKill.name), B36(math.floor(GetTime() - lastKill.at + 0.5)),
            Clean(Str(m.kf) or Str(m.kn)) }, ","))
    end
end

-- The level-up snapshot: when, where, and what gave the last experience.
local function Level(level)
    local _, money = Read(GetMoney)
    local ok, sub = Read(GetSubZoneText)
    local okM, map = Read(C_Map and C_Map.GetBestMapForUnit, "player")
    local src = "o"
    if lastXP and GetTime() - lastXP.at <= 5 then src = "k" .. Clean(lastXP.name) end
    if lastQuest and GetTime() - lastQuest.at <= 5 then src = "q" .. B36(lastQuest.id) end
    L.lvls[level] = table.concat({ TB(time()), okM and type(map) == "number" and B36(map) or "",
        ok and Clean(Str(sub)) or "", src, B36(type(money) == "number" and money or 0) }, ",")
end
Life.Level = Level

local XP_KILL
local function XPPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local head = fmt:match("^(.-%%d)")
    if not head then return nil end
    head = head:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    head = head:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    head = head:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
    return "^" .. head
end
local function OnXP(text)
    text = Str(text)
    XP_KILL = XP_KILL or XPPattern(COMBATLOG_XPGAIN_FIRSTPERSON)
    if not (text and XP_KILL) then return end
    local name = text:match(XP_KILL)
    if name then
        lastXP = { name = name, at = GetTime() }
        lastKill = lastXP
    end
end

local function OnPlayed(total)
    if type(total) ~= "number" or Secret(total) then return end
    L.played[#L.played + 1] = TB(time()) .. "," .. B36(total)
    while #L.played > Life.PLAYED do table.remove(L.played, 1) end
end

-- At the first 3.11 login: what Deeds and db.campaigns still hold goes in
-- first (the last 30 campaigns, the last 10 runs per dungeon), and a
-- character that could already ride has no first ride to record.
local function Begin()
    if not ns.myFull then return end   -- (the first bind comes before your name is known)
    if L.odd.s311 then TakeDeeds() return end
    local _, lv = Read(UnitLevel, "player")
    L.odd.s311 = type(lv) == "number" and lv or 0
    if L.odd.s311 >= 40 then L.odd.mount1 = "0" end
    Camps()
    L.odd.oldDeeds = "0,0"   -- (KeepRun, below, takes them)
    local all = {}
    for id, d in pairs((Record())) do
        for _, e in ipairs(type(d) == "table" and type(d.log) == "table" and d.log or {}) do
            if type(e) == "table" and type(e.t) == "number" then all[#all + 1] = { id = id, e = e } end
        end
    end
    table.sort(all, function(a, b) return a.e.t < b.e.t end)
    for _, x in ipairs(all) do pcall(KeepRun, x.id, x.e) end
    L.odd.gearT = 0
    Gear()
end
Life.Begin = Begin

-- Deaths and boss kills waiting for their run's summary (KeepRun takes those
-- between the door and the end). A day old or past 40, they go.
local function Pending(list, x)
    list[#list + 1] = x
    local now = time()
    while #list > 40 or (list[1] and (N36(list[1]:match("^(%w+)")) or 0) < now - 86400) do table.remove(list, 1) end
end
local CAUSE_CODE = { fall = "f", drown = "d", fatigue = "t", beast = "b" }

-- Resurrections you cast: [name] = "n,last", cap RAISED (fewest go).
Life.RAISED = 100
Life.RAISE = {}
for _, id in ipairs({ 2006, 2010, 10880, 10881, 20770, 7328, 10322, 10324, 20772, 20773, 2008, 20609, 20610,
    20776, 20777, 20484, 20739, 20742, 20747, 20748 }) do Life.RAISE[id] = true end
Life.FISHING = { [7620] = true, [7731] = true, [7732] = true, [18248] = true }
local sent
local function Raised(name)
    local p = Split(L.raised[name] or "", ",")
    local n = (N36(p[1]) or 0) + 1
    L.raised[name] = B36(n) .. "," .. TB(time())
    local count, worst, wn = 0, nil, nil
    for k, v in pairs(L.raised) do
        count = count + 1
        local x = N36(v:match("^(%w*)")) or 0
        if k ~= name and (not wn or x < wn or (x == wn and k < worst)) then worst, wn = k, x end
    end
    if count > Life.RAISED and worst then L.raised[worst] = nil end
end
function Life.Raised(name)
    local v = L and L.raised[name]
    if not v then return nil end
    local p = Split(v, ",")
    return { n = N36(p[1]) or 0, last = TN(p[2]) }
end

local function StoryEvent(event, a, b, c, d, e)
    if event == "CHAT_MSG_COMBAT_XP_GAIN" then
        OnXP(a)
    elseif event == "QUEST_TURNED_IN" then
        if type(a) == "number" and not Secret(a) then lastQuest = { id = a, at = GetTime() } end
    elseif event == "TIME_PLAYED_MSG" then
        OnPlayed(a)
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        if a == "player" and c == 8690 and not Secret(c) then L.odd.hearth = (L.odd.hearth or 0) + 1 end
        if a == "player" and not Secret(b) and sent and sent.guid == b then Raised(sent.name) end
        if a == "player" then sent = nil end
    elseif event == "UNIT_SPELLCAST_SENT" then
        -- a resurrection you cast: whom on (SENT names the target; SUCCEEDED confirms it)
        sent = nil
        if a == "player" and type(d) == "number" and not Secret(d) and Life.RAISE[d] and Str(b) and not Secret(c) then
            sent = { name = Str(b), guid = c }
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_START" then
        if a == "player" and type(c) == "number" and not Secret(c) and Life.FISHING[c] then
            fishing = GetTime()
            local r = Open()
            if r then r.casts = (r.casts or 0) + 1 end
        end
    elseif event == "UNIT_SPELLCAST_CHANNEL_STOP" then
        if a == "player" then fishing = nil end
    elseif event == "PLAYER_DEAD" then
        -- inside an instance: when, and the cause if the client shows it
        -- (outdoor deaths come from Record.lua, Life.Died)
        local okI, inside = pcall(IsInInstance)
        if okI and inside and not Secret(inside) then
            local cause = ""
            if ns.Foes and ns.Foes.Cause then
                local ok, _, how = pcall(ns.Foes.Cause)
                cause = ok and CAUSE_CODE[how] or ""
            end
            Pending(L.rdeaths, B36(time()) .. ":" .. cause)
        end
    elseif event == "ENCOUNTER_END" then
        -- (encounterID, name, difficulty, size, success)
        if d ~= nil and not Secret(d) and type(e) == "number" and not Secret(e) and e == 1 then Pending(L.rboss, B36(time())) end
    end
end
Life.StoryEvent = StoryEvent

local function Scan()
    if not (L and db) then return end
    local ok, now = pcall(Totals)
    if not ok then return end
    pcall(Camps)
    pcall(Gear)
    pcall(Home)
    SaveWeek()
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
            for i = #d.log - new + 1, #d.log do
                pcall(ChaseRun, id, { log = d.log, runs = d.runs - (#d.log - i) }, d.log[i])
                pcall(KeepRun, id, d.log[i])
            end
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
    pcall(Settled, seen, now)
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
            local okL, lv = Read(UnitLevel, u)
            list[#list + 1] = { name = name, class = Str(class), guild = Str(guild),
                lv = okL and type(lv) == "number" and lv > 0 and lv or nil }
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
        if p.lv then m.lv1, m.lv = m.lv1 or p.lv, p.lv end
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
        -- next version: different players met, counted for good (the list
        -- keeps 200); it starts at the list's size (Mugs' "met" ladder)
        if type(L.odd.metN) ~= "number" then
            local n = 0
            for _ in pairs(L.met) do n = n + 1 end
            L.odd.metN = n
        else
            L.odd.metN = L.odd.metN + 1
        end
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
        if idleRun > (L.odd.idleMax or 0) then
            L.odd.idleMax = idleRun
            -- 3.11: and where
            local okM, m = Read(C_Map and C_Map.GetBestMapForUnit, "player")
            local okS, sub = Read(GetSubZoneText)
            L.odd.idleMap = okM and type(m) == "number" and m or nil
            L.odd.idleSub = okS and Str(sub) or nil
        end
    else
        idleRun = 0
    end

    local ok, map = Read(C_Map and C_Map.GetBestMapForUnit, "player")
    if ok and type(map) == "number" then
        r.ln = type(r.ln) == "table" and r.ln or {}
        r.ln[map] = (r.ln[map] or 0) + s
    end
    pcall(StoryTick, act, s, ok and type(map) == "number" and map or nil)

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

-- Who this is (3.10.6), for the story's he or she, people and calling. The
-- client's own words, not the translated ones; a read that fails keeps the last.
local function Me()
    local me = L.me
    local ok, sex = Read(UnitSex, "player")
    if ok and (sex == 2 or sex == 3) then me.sex = sex end
    for k, fn in pairs({ race = UnitRace or false, class = UnitClass or false }) do
        local okT, _, token = pcall(fn, "player")
        me[k] = okT and Str(token) or me[k]
    end
    local okF, side = Read(UnitFactionGroup, "player")
    if okF and (side == "Alliance" or side == "Horde") then me.faction = side end
end
Life.Me = Me

---------------------------------------------------------------- reputation

-- Your standing with every faction, silently (3.10.6), for a later chapter.
-- Self-contained: its own frame, db.life.rep, repq and repw, and `rep` on a row.
--   rep[factionID] = "now,standing,now0,standing0,t0,standing.t ...|name":
--     now is the client's running total (below zero when hated), standing 1
--     (Hated) to 8 (Exalted). now0, standing0 and t0 are the first reading: where
--     you already stood when the recorder began, never a gain. Then when each
--     other standing was first reached with Warpath running, going down too.
--   repq[questID] = "times|faction.amount ...|copper|experience|item:count ...|last":
--     how often a quest was handed in since the recorder began and the coin,
--     experience (none at the top level) and items of all of them together; the
--     reputation is only the last time it could be told apart (an amount can be
--     below zero). An item counts when one quest alone was handed in within
--     REP_QUEST of it. test38 to test42 wrote only the first two.
--   repw[week] = "faction.gained.lost ...": a week at the top level, where a row
--     lasts 30 days of play (Joe, 2026-12-28: "Per month may be too long. How
--     about per week at 60?"). A week with no change isn't there. Over the cap
--     the two oldest become one, under the later week: "first week|...".
-- Only a change seen between two readings of one session is a gain or a loss.
-- What moved while Warpath wasn't looking is taken over without a word.
do
    Life.REPS, Life.REP_QUESTS = 150, 300
    Life.REP_WAIT = 1       -- UPDATE_FACTION comes in bursts: one read this long after the first
    Life.REP_SETTLE = 5     -- after a loading screen the client can answer with old figures
    Life.REP_QUEST = 2      -- a change this soon after a hand-in is the quest's
    Life.REP_WEEKS = 208    -- weeks with a change in them: four years
    -- Weeks turn on Tuesday 15:00 UTC, the American reset: early morning there,
    -- afternoon in Europe, so no evening is cut in two. Counted from 2025-12-30.
    Life.REP_EPOCH = 1767106800
    Life.QUEST_ITEMS = 8    -- different items kept for one quest
    Life.REP_JUMP = 5000    -- nothing gives this much at once: a misread, taken over as it is

    local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
    local function S36(n) return n < 0 and "-" .. B36(-n) or B36(n) end
    local function SN(s)
        if s and s:sub(1, 1) == "-" then return -(N36(s:sub(2)) or 0) end
        return N36(s) or 0
    end

    local function UnpackRep(s)
        if type(s) ~= "string" then return nil end
        local nums, name = s:match("^([^|]*)|(.*)$")
        if not nums then return nil end
        local p = Split(nums, ",")
        local f = { now = SN(p[1]), st = N36(p[2]), now0 = SN(p[3]), st0 = N36(p[4]), t0 = TN(p[5]), on = {}, name = Str(name) }
        for st, t in (p[6] or ""):gmatch("(%w+)%.(%w+)") do f.on[N36(st)] = TN(t) end
        return f
    end
    local function PackRep(f)
        local on = {}
        for st = 1, 8 do if f.on[st] then on[#on + 1] = B36(st) .. "." .. TB(f.on[st]) end end
        return table.concat({ S36(f.now), B36(f.st or 0), S36(f.now0), B36(f.st0 or 0), TB(f.t0), table.concat(on, " ") }, ",")
            .. "|" .. (f.name or ""):gsub("|", "")
    end
    local function UnpackQuest(s)
        if type(s) ~= "string" then return nil end
        local p = Split(s, "|")
        if not p[2] then return nil end
        local q = { n = N36(p[1]) or 0, rep = {}, coin = N36(p[3]) or 0, xp = N36(p[4]) or 0, items = {}, last = TN(p[6]) }
        for id, by in p[2]:gmatch("(%w+)%.(%-?%w+)") do q.rep[#q.rep + 1] = { id = N36(id), by = SN(by) } end
        for id, n in (p[5] or ""):gmatch("(%w+):(%w+)") do q.items[#q.items + 1] = { id = N36(id), n = N36(n) } end
        return q
    end
    local function PackQuest(q)
        local out = {}
        for i, x in ipairs(q.rep) do out[i] = B36(x.id) .. "." .. S36(x.by) end
        local items = {}
        for i, x in ipairs(q.items) do items[i] = B36(x.id) .. ":" .. B36(x.n) end
        return table.concat({ B36(q.n), table.concat(out, " "), B36(q.coin), B36(q.xp), table.concat(items, " "), TB(q.last) }, "|")
    end
    -- Life.Rep(529) -> { name, now, st, now0, st0, t0, on = { [standing] = when } }
    function Life.Rep(id) return L and UnpackRep(L.rep[id]) end
    -- Life.RepQuest(id) -> { n, coin, xp, last, rep = { { id, by }, ... }, items = { { id, n }, ... } }
    function Life.RepQuest(id) return L and UnpackQuest(L.repq[id]) end

    local WEEK = 7 * 86400
    local function WeekOf(t) return math.floor((t - Life.REP_EPOCH) / WEEK) end
    Life.RepWeekOf = WeekOf
    local function UnpackWeek(s)
        if type(s) ~= "string" then return nil end
        local from, list = s:match("^(%w+)|(.*)$")
        return UnpackGains(list or s), N36(from)
    end
    -- The weeks something changed in, oldest first.
    function Life.RepWeeks()
        local out = {}
        for w in pairs(L and L.repw or {}) do out[#out + 1] = w end
        table.sort(out)
        return out
    end
    -- Life.RepWeek(week) -> { t0, t1, weeks (over 1: joined at the cap), rep = { [factionID] = { gained, lost } } }
    function Life.RepWeek(w)
        local rep, from = UnpackWeek(L and L.repw[w])
        if not rep then return nil end
        from = from or w
        return { t0 = Life.REP_EPOCH + from * WEEK, t1 = Life.REP_EPOCH + (w + 1) * WEEK, weeks = w - from + 1, rep = rep }
    end
    local function AddWeek(w, id, up, down)
        local rep, from = UnpackWeek(L.repw[w])
        rep = rep or {}
        AddGains(rep, id, up, down)
        L.repw[w] = (from and B36(from) .. "|" or "") .. PackGains(rep)
        local list = Life.RepWeeks()
        while #list > math.max(2, Life.REP_WEEKS) do
            local a, b = table.remove(list, 1), list[1]
            local old, first = UnpackWeek(L.repw[a])
            local into = UnpackWeek(L.repw[b])
            for k, x in pairs(old) do AddGains(into, k, x[1], x[2]) end
            L.repw[b], L.repw[a] = B36(first or a) .. "|" .. PackGains(into), nil
        end
    end

    -- Once: 3.10.6-test38 kept a top-level row's gains on the row. A faction's
    -- can't be older than the row or its own first reading: when that is this
    -- week they go to the week, else they stay on the row, where they are true.
    function Life.RepToWeeks()
        local r = Open()
        if not (r and r.mo and type(r.rep) == "table") then return end
        local w = WeekOf(time())
        for id, x in pairs(r.rep) do
            local f = UnpackRep(L.rep[id])
            if f and f.t0 and WeekOf(math.max(f.t0, r.t0 or 0)) == w then
                AddWeek(w, id, x[1], x[2])
                r.rep[id] = nil
            end
        end
        if not next(r.rep) then r.rep = nil end
    end

    local function Size(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

    -- [factionID] = { now, standing, name }. The list leaves out what stands
    -- under a header folded in the reputation window (never unfolded here), so
    -- every faction met before is asked for by its number too.
    local function Standings()
        local C, out = C_Reputation, {}
        if type(C) ~= "table" then return out end
        local function Take(d, id)
            if Secret(d) or type(d) ~= "table" then return end
            if not id then
                local okH, header = Read(function() return d.isHeader end)
                local okR, own = Read(function() return d.isHeaderWithRep end)
                if not okH or not okR or (header and not own) then return end
                id = Num(d.factionID)
            end
            local now, st = Num(d.currentStanding), Num(d.reaction)
            if id and id > 0 and now and st and st >= 1 and st <= 8 then out[id] = { now = now, st = st, name = Str(d.name) } end
        end
        local _, n = Read(C.GetNumFactions)
        for i = 1, math.min(Num(n) or 0, 400) do
            local ok, d = Read(C.GetFactionDataByIndex, i)
            if ok then pcall(Take, d) end
        end
        for id in pairs(L.rep) do
            if not out[id] then
                local ok, d = Read(C.GetFactionDataByID, id)
                if ok then pcall(Take, d, id) end
            end
        end
        return out
    end

    local live = {}         -- factions read since login: only their changes count
    local hands = {}        -- quests handed in a moment ago: { id, t }
    local first             -- when the burst now waiting to be read began
    local screen, away, quiet = false, false, 0

    -- The one quest handed in between two moments, or nil.
    local function Quest(from, to)
        local q, n = nil, 0
        for _, h in ipairs(hands) do
            if h.t >= from and h.t <= to then q, n = h.id, n + 1 end
        end
        if n == 1 then return q end
    end
    -- Over the cap the quest handed in least goes, the longest ago first.
    local function SaveQuest(id, q)
        L.repq[id] = PackQuest(q)
        if Size(L.repq) <= Life.REP_QUESTS then return end
        local worst, wn, wt
        for k, s in pairs(L.repq) do
            local x = k ~= id and UnpackQuest(s)
            if x then
                local n, t = x.n, x.last or 0
                if not wn or n < wn or (n == wn and (t < wt or (t == wt and k < worst))) then worst, wn, wt = k, n, t end
            end
        end
        if worst then L.repq[worst] = nil end
    end
    local function HandIn(id, xp, coin)
        local now = GetTime()
        for i = #hands, 1, -1 do if now - hands[i].t > 60 then table.remove(hands, i) end end
        hands[#hands + 1] = { id = id, t = now }   -- (a hidden one still counts as a hand-in)
        if not (L and id) then return end
        local q = UnpackQuest(L.repq[id]) or { n = 0, rep = {}, coin = 0, xp = 0, items = {} }
        local r = Open()
        q.n, q.last = q.n + 1, time()
        q.coin = q.coin + math.max(coin or 0, 0)
        if not (r and r.mo) then q.xp = q.xp + math.max(xp or 0, 0) end
        SaveQuest(id, q)
    end

    -- A quest's reward comes as "You receive item: [Link]x5.": the chat line
    -- only, never the bags. Whose it was is clear once REP_QUEST has gone by.
    local ONE, MANY
    local function Line(fmt)
        fmt = Str(fmt)
        if not fmt then return nil end
        fmt = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2"):gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
        return "^" .. fmt:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
    end
    local function Item(text)
        text = Str(text)
        if not (L and text and C_Timer and C_Timer.After) then return end
        ONE, MANY = ONE or Line(LOOT_ITEM_PUSHED_SELF), MANY or Line(LOOT_ITEM_PUSHED_SELF_MULTIPLE)
        local link, n
        if MANY then link, n = text:match(MANY) end
        if not link and ONE then link = text:match(ONE) end
        local item = link and tonumber(link:match("|Hitem:(%d+)"))
        if not item then return end
        local at = GetTime()
        C_Timer.After(Life.REP_QUEST + 0.1, function()
            pcall(function()
                local id = L and Quest(at - Life.REP_QUEST, at + Life.REP_QUEST)
                local q = id and UnpackQuest(L.repq[id])
                if not q then return end
                local x
                for _, y in ipairs(q.items) do if y.id == item then x = y end end
                if not x and #q.items < Life.QUEST_ITEMS then x = { id = item, n = 0 } q.items[#q.items + 1] = x end
                if not x then return end
                x.n = x.n + (tonumber(n) or 1)
                L.repq[id] = PackQuest(q)
            end)
        end)
    end

    local function RepRead(t)
        local now, changed, count = GetTime(), {}, Size(L.rep)
        for id, x in pairs(Standings()) do
            local f = UnpackRep(L.rep[id])
            if not f then
                if count < Life.REPS then
                    count = count + 1
                    L.rep[id] = PackRep({ now = x.now, st = x.st, now0 = x.now, st0 = x.st, t0 = time(), on = {}, name = x.name })
                    live[id] = true
                end
            else
                local by = x.now - f.now
                if by ~= 0 or x.st ~= f.st then
                    if live[id] and math.abs(by) < Life.REP_JUMP then
                        if by ~= 0 then changed[#changed + 1] = { id = id, by = by } end
                        if x.st ~= f.st and not f.on[x.st] then f.on[x.st] = time() end
                    end
                    f.now, f.st, f.name = x.now, x.st, x.name or f.name
                    L.rep[id] = PackRep(f)
                end
                live[id] = true
            end
        end
        if #changed == 0 then return end
        local r = Open()
        local w = r and r.mo and WeekOf(time() - math.floor(now - (t or now)))   -- (when it changed, not when it was read)
        for _, x in ipairs(r and changed or {}) do
            local up, down = math.max(x.by, 0), math.max(-x.by, 0)
            if w then
                AddWeek(w, x.id, up, down)
            else
                r.rep = type(r.rep) == "table" and r.rep or {}
                AddGains(r.rep, x.id, up, down)
            end
        end
        local id = t and now - t < Life.REP_QUEST + Life.REP_WAIT and Quest(t - Life.REP_QUEST, now)
        local q = id and UnpackQuest(L.repq[id])
        if not q then return end
        table.sort(changed, function(a, b) if a.by ~= b.by then return a.by > b.by end return a.id < b.id end)
        q.rep = changed
        L.repq[id] = PackQuest(q)
    end

    local waiting
    local Wait
    local function Due()
        waiting = nil
        if not (L and first) or screen or away then return end   -- (the end of the loading screen asks again)
        local left = quiet - GetTime()
        if left > 0 then return Wait(left) end
        local t = first
        first = nil
        RepRead(t)
    end
    function Wait(s)
        if waiting or not (C_Timer and C_Timer.After) then return end
        waiting = true
        C_Timer.After(s, function() waiting = nil pcall(Due) end)
    end

    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event, id, xp, coin)
        pcall(function()
            local now = GetTime()
            if event == "LOADING_SCREEN_ENABLED" then screen = true
            elseif event == "PLAYER_LEAVING_WORLD" then away = true
            elseif event == "LOADING_SCREEN_DISABLED" or event == "PLAYER_ENTERING_WORLD" then
                if event == "PLAYER_ENTERING_WORLD" then away = false else screen = false end
                quiet, first = now + Life.REP_SETTLE, first or now
                Wait(Life.REP_SETTLE)
            elseif event == "QUEST_TURNED_IN" then
                HandIn(Num(id), Num(xp), Num(coin))
            elseif event == "CHAT_MSG_LOOT" then
                Item(id)
            else   -- UPDATE_FACTION and the chat line: something changed, whatever they say
                first = first or now
                if not (screen or away) then Wait(Life.REP_WAIT) end
            end
        end)
    end)
    for _, e in ipairs({ "UPDATE_FACTION", "CHAT_MSG_COMBAT_FACTION_CHANGE", "QUEST_TURNED_IN", "CHAT_MSG_LOOT", "PLAYER_ENTERING_WORLD",
        "PLAYER_LEAVING_WORLD", "LOADING_SCREEN_ENABLED", "LOADING_SCREEN_DISABLED" }) do
        pcall(frame.RegisterEvent, frame, e)
    end
end

---------------------------------------------------------------- the first mount

-- What it took to get there (3.10.6; Joe, 2026-12-28: "The mount is a BIG
-- moment"). Beside the ride1 moment (time, land, level, money left, yards on
-- foot), for a character whose first ride is still to come:
--   feet  = "level.yards ...": yards on foot when each level came
--   mount = "before,big,next": money before the purchase, then the one or two
--           largest sums paid to a merchant or trainer in the ten minutes before
--           that ride (the riding lesson and the mount). Only sums of 5 gold or
--           more: spells and repairs cost less, and a mount that was a gift has
--           no price. Not there when nothing like it was paid since login.
do
    Life.BIG = 50000            -- 5 gold, in copper
    Life.BUY_WINDOW = 600

    local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
    local money, open, closed = nil, {}, -10
    local spent = {}            -- { t, before, by }, oldest first
    local SHOP = { MERCHANT_SHOW = "m", TRAINER_SHOW = "t", MERCHANT_CLOSED = "m", TRAINER_CLOSED = "t" }

    function Life.Bought()      -- at the first ride
        local now, big, nxt = GetTime(), nil, nil
        for _, x in ipairs(spent) do
            if now - x.t <= Life.BUY_WINDOW then
                if not big or x.by > big.by then big, nxt = x, big
                elseif not nxt or x.by > nxt.by then nxt = x end
            end
        end
        spent = {}
        if not big then return end
        local first = nxt and nxt.t < big.t and nxt or big
        L.mount = table.concat({ B36(first.before), B36(big.by), nxt and B36(nxt.by) or "" }, ",")
    end

    -- Life.FirstRide() -> { t, z, lv, money, foot, before, paid = { big, next } },
    -- before and paid only when it was seen bought; nil when it isn't known.
    function Life.FirstRide()
        if not L or not L.odd.mount1 or L.odd.mount1 == "0" then return nil end
        for i = #L.moments, 1, -1 do
            local m = Life.ReadMoment(i)
            if m and m.k == "ride1" then
                local p = Split(m.s or "", ",")
                local r = { t = m.t, z = m.z, lv = N36(p[1]), money = N36(p[2]) or 0, foot = N36(p[3]) or 0 }
                if L.mount then
                    local b = Split(L.mount, ",")
                    r.before, r.paid = N36(b[1]), { N36(b[2]), N36(b[3]) }
                end
                return r
            end
        end
    end
    function Life.Feet(level)
        for lv, y in ((L and L.feet) or ""):gmatch("(%w+)%.(%w*)") do
            if N36(lv) == level then return N36(y) or 0 end
        end
    end

    -- Once a login: a first ride from before 3.10.6 without any ground ridden was
    -- a flight. Its line stays in `moments`; the real one can still come.
    function Life.NotAFlight()
        local o = L.odd
        if o.mount1 and o.mount1 ~= "0" and (o.ride or 0) < Life.RIDDEN then o.mountWas, o.mount1 = o.mount1, nil end
    end

    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event, level)
        pcall(function()
            if event == "PLAYER_LEVEL_UP" then
                level = Num(level)
                if L and level and not Life.Feet(level) then
                    L.feet = (L.feet and L.feet .. " " or "") .. B36(level) .. "." .. B36(L.odd.foot or 0)
                end
            elseif event == "PLAYER_MONEY" or event == "PLAYER_ENTERING_WORLD" then
                local ok, now = Read(GetMoney)
                now = ok and Num(now)
                if not now then money = nil return end
                local by = (money or now) - now
                if event == "PLAYER_MONEY" and by >= Life.BIG and L and not L.odd.mount1
                    and (next(open) or GetTime() - closed <= 2) then
                    spent[#spent + 1] = { t = GetTime(), before = money, by = by }
                end
                money = now
            elseif event:find("SHOW") then open[SHOP[event]] = true
            else
                open[SHOP[event]] = nil
                closed = GetTime()
            end
        end)
    end)
    for _, e in ipairs({ "PLAYER_LEVEL_UP", "PLAYER_MONEY", "PLAYER_ENTERING_WORLD", "MERCHANT_SHOW", "MERCHANT_CLOSED",
        "TRAINER_SHOW", "TRAINER_CLOSED" }) do
        pcall(frame.RegisterEvent, frame, e)
    end
end

---------------------------------------------------------------- wiring

local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, level, b, c, d, e)
    if not L then return end
    if event == "PLAYER_ENTERING_WORLD" then
        pcall(Me)   -- (hidden or not there yet when the addon loaded)
    elseif event == "PLAYER_LEVEL_UP" then
        pcall(function()
            if type(level) ~= "number" or Secret(level) then return end
            Scan()
            Row(level)
            Life.Mark("lvl", level)
            Level(level)
        end)
    elseif event == "PLAYER_LOGOUT" then
        pcall(Scan)
        pcall(SaveWeek)
    else
        pcall(StoryEvent, event, level, b, c, d, e)
    end
end)
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:RegisterEvent("PLAYER_LOGOUT")
-- 3.11: read only, like Deeds (the XP line names the creature; never the combat log)
for _, e in ipairs({ "CHAT_MSG_COMBAT_XP_GAIN", "QUEST_TURNED_IN", "TIME_PLAYED_MSG", "PLAYER_DEAD", "ENCOUNTER_END" }) do
    pcall(frame.RegisterEvent, frame, e)
end
for _, e in ipairs({ "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, e, "player") else pcall(frame.RegisterEvent, frame, e) end
end

local ticking
ns.OnBind(function()
    db, gdb = ns.db, ns.gdb
    if not db then return end
    local ok, l = pcall(Store)
    L = ok and l or nil
    seen, last, carry = nil, nil, 0
    week, whoIdx, lastMap, lastYards, wasDead, inCity, fishing, sent = nil, nil, nil, nil, nil, nil, nil, nil
    if L then pcall(Mend) pcall(Me) pcall(Begin) pcall(Scan) pcall(Row) pcall(Life.RepToWeeks) pcall(Life.NotAFlight) end
    if not ticking and C_Timer and C_Timer.NewTicker then
        ticking = true
        C_Timer.NewTicker(1, function() pcall(Life.Tick) end)
    end
end)
