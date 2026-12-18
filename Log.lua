-- Warpath: Log
-- The guild war log (docs/design/guild-sync-plan.md): every guildmate's
-- numbered kills and deaths, kept account-wide, in the circle (guild) the
-- character is in now. This file stores, files and answers; the exchange
-- between players (hello, Have, relay) is Share.lua's and Sync.lua's.
--
-- An event is "originator + session + number" wherever it came from:
--   originator  a character's name (compared as ns.IsMe does: no spaces,
--               dashes or case) plus this account's random install ID
--   session     the server time at login; nothing saved, so a crash, a
--               restored backup or a second PC always gets a new one
--   number      1, 2, 3 within the session, no gaps
-- A character's first-run seed (LogSeed.lua) is the originator
-- name@"seed", session = the seed version, so a second run is identical.
--
-- Saved: WarpathGlobal.log = { v, install, chars = { [name] = { last,
-- seed, seedCircle, guilds = { [circle id] = { first seen, last seen } }
-- (3.9.0) } }, circles = { [id] = { kind, faction, name, v,
-- people = "entries", o = { { n = name, id = install, p = "person map",
-- f = "fold", k = class token, l = level (3.9.0, optional) } },
-- days = { [UTC day] = "one string for the whole circle" },
-- bad = { [day] = "a day string this release couldn't read, kept as is" },
-- forgot = { [name] = true }, filled = true (allies: the first-run fill
-- ran) } } }. Per-character data is never read for writing: the log only
-- adds this table.
--
-- 3.9.0 (docs/design/allies.md, step 1): besides the guild's circle, your
-- own events are filed in a circle of their own, "allies:<faction>", with
-- the same session and number, in any guild or none. It is never sent,
-- answered for or counted by the exchange: everything the exchange uses
-- (Circle, Mem, Have, Digest, Fingerprint, Events, Tally...) means the
-- guild. A former guild's log can be read (Former), never written.
local ADDON, ns = ...
local P = ns.LogPack
local U, floor, concat = P.U, math.floor, table.concat

local Log = {
    VERSION = 1,       -- WarpathGlobal.log's own version
    DAYFMT = 1,        -- day string format
    SEED = 1,          -- seed version (LogSeed.lua)
    WILDS_SEED = 2,    -- the wilds seed's session under the seed originator (3.9.0)
    WINDOW_DAYS = 30,  -- detail window; older whole sessions fold (decision 2, Claude's pick)
    DAY_CAP = 500,     -- events per originator per day (decision 13)
    AHEAD = 600,       -- refuse events dated more than this many seconds ahead
    RENAME_SHARE = 0.5, -- a renamed guild carries its log when this share is on the new roster (decision 10)
    VICTIMS = 20,      -- recent victims kept per row for the pages
    WEEK = 7 * 86400,  -- folds go a fixed UTC week at a time (weeks since the epoch), so everyone's are identical
}

local function Norm(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end
local function Now()
    local ok, t = pcall(GetServerTime)
    if ok and type(t) == "number" and t > 0 then return t end
    return time()
end
local function Key(name, install) return Norm(name) .. "@" .. tostring(install) end
local function Secret(v) return issecretvalue and issecretvalue(v) end
local function WeekOf(session) return floor(session / Log.WEEK) end
Log.Norm, Log.Now, Log.Key, Log.WeekOf = Norm, Now, Key, WeekOf

local store   -- WarpathGlobal.log
local cur     -- the guild circle open now, in memory; nil outside a guild
local allies  -- your own events' circle (allies:<faction>), in memory; never the exchange's
local formers = {} -- [id] = { T = tally, name } or false: former guilds read, never written
local state = { decided = false, noGuild = 0, loginAt = nil, session = Now(), num = 0, pending = {},
    broken = {}, tooNew = false, lastRoster = -1000 }
local stats = { filed = 0, dup = 0, ahead = 0, capped = 0, stranger = 0, corrupt = 0, forgotten = 0,
    circle = 0, off = 0, unmapped = 0 }
Log.stats, Log.state = stats, state

local function Print(msg) if ns.Print then ns.Print(msg) else print(msg) end end

---------------------------------------------------------------------------
-- The fingerprint: two sums of a hash of every identity held (in detail
-- or folded), plain arithmetic. Order-free, so it doesn't matter when or
-- whether anyone folded.
---------------------------------------------------------------------------

local P1, P2 = 67108859, 33554393
local function StrHash(s, p, mul)
    local h = 7
    for i = 1, #s do h = (h * mul + s:byte(i)) % p end
    return h
end
local function Mix(x, p, c)
    for _ = 1, 3 do x = (x * x + c) % p end
    return x
end
local function IdHash(o, session, num)
    local a = (o.h1 + (session % P1) * 40503 + (num % P1) * 2654435) % P1
    local b = (o.h2 + (session % P2) * 69069 + (num % P2) * 1103515) % P2
    return Mix(a, P1, 12345), Mix(b, P2, 54321)
end
local function FpAdd(c, o, session, num, sign)
    local a, b = IdHash(o, session, num)
    c.fp1, c.fp2, c.fpn = (c.fp1 + sign * a) % P1, (c.fp2 + sign * b) % P2, c.fpn + sign
end

---------------------------------------------------------------------------
-- A circle in memory
---------------------------------------------------------------------------

local function NewMem(id)
    return { id = id, origins = {}, byKey = {}, people = {}, pidx = {}, days = {}, bad = {}, forgot = {},
        count = 0, changes = 0, fp1 = 0, fp2 = 0, fpn = 0 }
end

local function Intern(c, entry)
    local i = c.pidx[entry]
    if not i then
        i = #c.people + 1
        c.people[i], c.pidx[entry] = entry, i
        c.meta = true
    end
    return i
end

local function Origin(c, name, install)
    local key = Key(name, install)
    local o = c.byKey[key]
    if o then return o end
    o = { key = key, name = name, install = tostring(install), norm = Norm(name), idx = #c.origins + 1,
        pmap = {}, rev = {}, maxPerson = 0, sess = {}, times = {}, perDay = {}, foldTo = {}, closed = {}, changes = 0,
        h1 = StrHash(key, P1, 131), h2 = StrHash(key, P2, 257) }
    c.origins[o.idx], c.byKey[key] = o, o
    c.meta = true
    return o
end

local function SetPerson(o, n, pi)
    o.pmap[n], o.rev[pi] = pi, o.rev[pi] or n
    if n > o.maxPerson then o.maxPerson = n end
end

local function Held(o, session, num)
    local s = o.sess[session]
    if s and s[num] then return true end
    local f = o.foldTo[session]
    return f ~= nil and num <= f
end

-- Store one record. No checks: callers check.
local function Put(c, o, session, num, rec, t)
    local s = o.sess[session]
    if not s then s = {} o.sess[session], o.times[session] = s, {} end
    s[num], o.times[session][num] = rec, t
    local day = P.DayOf(t)
    o.perDay[day] = (o.perDay[day] or 0) + 1
    c.days[day] = true
    c.count, c.changes, o.changes = c.count + 1, c.changes + 1, o.changes + 1
    FpAdd(c, o, session, num, 1)
end

-- A fold also stands for its seed base (the all-time figures a seed fold
-- starts from) as one pseudo-identity, session 0 number 0, so two holders
-- differ in the fingerprint when only one has an originator's seed fold.
local function SetFold(c, o, raw)
    local f = P.UnpackFold(raw)
    if not f then return false end
    for s, n in pairs(o.foldTo) do for i = 1, n do FpAdd(c, o, s, i, -1) end end
    if o.seedBase then FpAdd(c, o, 0, 0, -1) end
    o.foldRaw, o.fold, o.foldTo, o.seedBase = raw, (not f.unknown) and f or nil, {}, nil
    for _, cv in ipairs(f.unknown and {} or f.covers) do
        o.foldTo[cv[1]] = cv[2]
        for i = 1, cv[2] do FpAdd(c, o, cv[1], i, 1) end
    end
    if not f.unknown and (f.seed or 0) > 0 then o.seedBase = true FpAdd(c, o, 0, 0, 1) end
    c.changes, o.changes, c.meta = c.changes + 1, o.changes + 1, true
    return true
end

-- Detail a fold now covers goes (it's counted in the fold).
local function DropCovered(c, o)
    for s, n in pairs(o.foldTo) do
        local recs = o.sess[s]
        if recs then
            for num in pairs(recs) do
                if num <= n then
                    local day = P.DayOf(o.times[s][num])
                    c.days[day] = true
                    o.perDay[day] = (o.perDay[day] or 1) - 1
                    FpAdd(c, o, s, num, -1)
                    c.count = c.count - 1
                    recs[num], o.times[s][num] = nil, nil
                end
            end
            if not next(recs) then o.sess[s], o.times[s] = nil, nil end
        end
    end
    o.changes, c.changes = o.changes + 1, c.changes + 1
end

-- How far an originator is folded, as one number for Have: nil no fold,
-- 1 a seed fold only, else 2 + the newest whole week folded.
local function FoldMark(o)
    if not o.foldRaw then return nil end
    local w
    for s in pairs(o.foldTo) do local x = WeekOf(s) if not w or x > w then w = x end end
    return w and w + 2 or 1
end
Log.FoldMark = FoldMark
-- Does a fold mark cover this session (its week is folded)?
local function Covered(mark, session) return mark ~= nil and WeekOf(session) + 2 <= mark end
Log.Covered = Covered

-- A day string: DAYFMT, then groups of (origin index, session, count,
-- records). Parsed whole into a list first, so a bad one adds nothing.
local function ParseDay(c, s)
    local fmt, i = P.RU(s, 1)
    if fmt ~= Log.DAYFMT then error("day format " .. tostring(fmt)) end
    local list = {}
    while i <= #s do
        local idx, session, n
        idx, i = P.RU(s, i) if not idx then error("cut") end
        session, i = P.RU(s, i) if not session then error("cut") end
        n, i = P.RU(s, i) if not n then error("cut") end
        local o = c.savedIdx[idx]
        if not o then error("origin " .. idx) end
        for _ = 1, n do
            local rec, _, num, dt, nxt = P.Head(s, i)
            if not rec then error("record") end
            list[#list + 1] = { o, session, num, rec, session + dt }
            i = nxt
        end
    end
    for _, r in ipairs(list) do
        if not Held(r[1], r[2], r[3]) then Put(c, r[1], r[2], r[3], r[4], r[5]) end
    end
end

local function Load(id)
    local c = NewMem(id)
    local sv = store.circles[id]
    if not sv then return c end
    if (sv.v or 1) > Log.VERSION then error("written by a newer Warpath") end
    local s, i = sv.people or "", 1
    while i <= #s do
        local e, j = P.RStr(s, i)
        if not e then error("people list") end
        Intern(c, e)
        i = j
    end
    c.savedIdx = {}
    for idx, so in ipairs(sv.o or {}) do
        local o = Origin(c, so.n, so.id)
        c.savedIdx[idx] = o
        if type(so.k) == "string" then o.cls = so.k end
        if type(so.l) == "number" then o.lvl = so.l end
        local p, k = so.p or "", 1
        while k <= #p do
            local n, pi
            n, k = P.RU(p, k) if not n then error("person map") end
            pi, k = P.RU(p, k) if not pi or not c.people[pi] then error("person map") end
            SetPerson(o, n, pi)
        end
        if so.f and not SetFold(c, o, so.f) then error("fold of " .. tostring(so.n)) end
        local cs, q = so.c or "", 1
        while q <= #cs do
            local s, last
            s, q = P.RU(cs, q) if not s then error("closed sessions") end
            last, q = P.RU(cs, q) if not last then error("closed sessions") end
            o.closed[s] = last
        end
    end
    for name, v in pairs(sv.forgot or {}) do c.forgot[name] = v end
    c.filled = sv.filled
    for day, raw in pairs(sv.bad or {}) do c.bad[day] = raw end
    for day, str in pairs(sv.days or {}) do
        local ok, err = pcall(ParseDay, c, str)
        if not ok then
            c.bad[day] = str -- kept as it was, never rewritten
            Print("the guild log couldn't read one day of " .. tostring(sv.name) .. ": " .. tostring(err))
        end
    end
    c.days, c.meta = {}, false -- nothing to write yet
    return c
end

---------------------------------------------------------------------------
-- Saving: only at logout or /reload (when the client writes saved data),
-- or when the circle changes. Days are rebuilt only where something new
-- landed.
---------------------------------------------------------------------------

local function PackDay(list)
    table.sort(list, function(a, b)
        if a[1] ~= b[1] then return a[1] < b[1] end
        if a[2] ~= b[2] then return a[2] < b[2] end
        return a[3] < b[3]
    end)
    local out, i = { U(Log.DAYFMT) }, 1
    while i <= #list do
        local j = i
        while j + 1 <= #list and list[j + 1][1] == list[i][1] and list[j + 1][2] == list[i][2] do j = j + 1 end
        out[#out + 1] = U(list[i][1]) .. U(list[i][2]) .. U(j - i + 1)
        for k = i, j do out[#out + 1] = list[k][4] end
        i = j + 1
    end
    return concat(out)
end

local function SaveCircle(c)
    if not (c and store) or state.broken[c.id] then return end
    local sv = store.circles[c.id]
    if not sv then
        local kind, faction, name = c.id:match("^(%w+):([^:]*):?(.*)$")
        sv = { kind = kind, faction = faction, name = name ~= "" and name or nil, days = {} }
        store.circles[c.id] = sv
        c.meta = true
    end
    sv.v, sv.days = Log.VERSION, sv.days or {}
    if c.meta then
        local ppl = {}
        for i, e in ipairs(c.people) do ppl[i] = P.Str(e) end
        sv.people = concat(ppl)
        sv.o = {}
        for i, o in ipairs(c.origins) do
            local keys, pm = {}, {}
            for n in pairs(o.pmap) do keys[#keys + 1] = n end
            table.sort(keys)
            for _, n in ipairs(keys) do pm[#pm + 1] = U(n) .. U(o.pmap[n]) end
            local cl, ss = {}, {}
            for s in pairs(o.closed) do ss[#ss + 1] = s end
            table.sort(ss)
            for _, s in ipairs(ss) do cl[#cl + 1] = U(s) .. U(o.closed[s]) end
            sv.o[i] = { n = o.name, id = o.install, p = concat(pm), f = o.foldRaw, c = #cl > 0 and concat(cl) or nil,
                k = o.cls, l = o.lvl }
        end
    end
    if next(c.days) then
        local buckets = {}
        for day in pairs(c.days) do buckets[day] = {} end
        for _, o in ipairs(c.origins) do
            for session, recs in pairs(o.sess) do
                local times = o.times[session]
                for num, rec in pairs(recs) do
                    local b = buckets[P.DayOf(times[num])]
                    if b then b[#b + 1] = { o.idx, session, num, rec } end
                end
            end
        end
        for day, list in pairs(buckets) do sv.days[day] = #list > 0 and PackDay(list) or nil end
    end
    sv.bad = next(c.bad) and c.bad or nil
    sv.forgot = next(c.forgot) and c.forgot or nil
    sv.filled = c.filled
    c.days, c.meta = {}, false
end

local NoteGuild -- below
-- The guild's circle, then yours (an error in yours is one line and
-- never stops the guild's).
function Log.Save()
    local ok, err = pcall(SaveCircle, cur)
    if allies then
        local okA, errA = pcall(SaveCircle, allies)
        if not okA then Print("couldn't save your own war log: " .. tostring(errA)) end
    end
    if NoteGuild then pcall(NoteGuild, state.circleId) end
    if not ok then error(err, 0) end
end

---------------------------------------------------------------------------
-- Root, identity, circles
---------------------------------------------------------------------------

local function NewInstall()
    local mix = Now() % 1000003 + floor((GetTime() * 1000) % 1000003)
    if debugprofilestop then mix = mix + floor(debugprofilestop() * 1000) % 1000003 end
    local out = {}
    for i = 1, 8 do
        out[i] = U((math.random(0, 31) + mix) % 32)
        mix = floor(mix / 7) + i * 13
    end
    return concat(out)
end

local function Root()
    if store then return store end
    if type(WarpathGlobal) ~= "table" then return nil end
    local g = WarpathGlobal
    if type(g.log) ~= "table" then g.log = { v = Log.VERSION } end
    if (g.log.v or 1) > Log.VERSION then state.tooNew = true return nil end
    g.log.circles, g.log.chars = g.log.circles or {}, g.log.chars or {}
    if type(g.log.install) ~= "string" then g.log.install = NewInstall() end
    store = g.log
    return store
end
Log.Root = Root

-- Your name as guildmates see it, the one name the log knows you by. On
-- WoW Forever UnitName gives the first name only ("Lethality") while
-- addon-message senders and the roster give "First Last"; UnitFullName
-- gives first and last. So: first .. " " .. last, in the roster's spelling
-- once the roster has you. Its key (Norm) never changes with the spelling.
local mine -- { name, roster = true once the roster's spelling is in }
local function MyName()
    if mine and (mine.roster or not (ns.Roster and ns.Roster.loaded)) then return mine.name end
    local first = ns.myName or (UnitName and UnitName("player"))
    local ok, a, b = pcall(UnitFullName or function() end, "player")
    if ok and type(a) == "string" and a ~= "" and not Secret(a) then
        first = a
        if type(b) == "string" and b ~= "" and not Secret(b) then first = a .. " " .. b end
    end
    if type(first) ~= "string" or first == "" then return first end
    local found = ns.Roster and ns.Roster.Find and ns.Roster.Find(first)
    if found and Norm(found) ~= Norm(first) then found = nil end
    mine = { name = found or first, roster = found and true or nil }
    return mine.name
end
Log.MyName = MyName
Log.IsMine = function(name) local m = MyName() return m ~= nil and Norm(name) == Norm(m) end
local function CharEntry()
    local k = Norm(MyName())
    local e = store.chars[k]
    if not e then e = {} store.chars[k] = e end
    return e
end

-- 3.8.6-test1 named you by your first name only (UnitName), so its log
-- has your characters' "chars" entries and originators (your own install
-- and your seed) under "Lethality" where guildmates know "Lethality
-- Starunner". Carried over to the full name in the saved data, before a
-- circle loads: an originator is renamed (same install, same events, same
-- fold and closures) and a chars entry moves to the full name's key, seed
-- flag and all, so the seed never runs again. Nothing else changes, and
-- where the full name already has its own entry or originator the short
-- one is left as it was. Your characters' full names come from
-- WarpathGlobal.chars ("First-Last", the Ledger's keys) and from you now.
local function CarryShortNames()
    local full = {} -- short key -> "First Last"
    local function Add(name)
        if type(name) ~= "string" then return end
        local first, last = name:match("^([^%s%-]+)[%s%-]+([^%s%-]+)$")
        if first and last then full[Norm(first)] = first .. " " .. last end
    end
    for k in pairs(type(WarpathGlobal.chars) == "table" and WarpathGlobal.chars or {}) do Add(k) end
    Add(MyName())
    for short, name in pairs(full) do
        local long = Norm(name)
        local e = store.chars[short]
        if type(e) == "table" and store.chars[long] == nil then store.chars[long], store.chars[short] = e, nil end
        for _, sv in pairs(store.circles) do
            local have = {}
            for _, so in ipairs(type(sv) == "table" and sv.o or {}) do have[Key(so.n, so.id)] = true end
            for _, so in ipairs(type(sv) == "table" and sv.o or {}) do
                if Norm(so.n) == short and (so.id == store.install or so.id == "seed")
                    and not have[Key(name, so.id)] then
                    so.n, have[Key(name, so.id)] = name, true
                end
            end
        end
    end
end
Log.CarryShortNames = function() if Root() then return pcall(CarryShortNames) end end

local function Roster()
    local set = {}
    for _, r in ipairs(ns.Ledger and ns.Ledger.Roster() or {}) do set[Norm(r[1])] = true end
    return set
end
Log.RosterSet = Roster

local function Own(c)
    return Origin(c, MyName(), store.install)
end

-- Yours: an originator of this account's install (any of your characters)
-- or the seed of one of your characters.
local function Mine(o)
    return o.install == store.install or (o.install == "seed" and store.chars[o.norm] ~= nil)
end
Log.Mine = function(o) return store ~= nil and Mine(o) end

-- A record with its person number changed; nil when it can't be read (a
-- version this release doesn't know can't be renumbered).
local function Renumber(rec, session, person)
    local e = P.Unpack(rec, session)
    if not e or e.unknown then return nil end
    e.person = person
    return P.Pack(e, session)
end

-- Copy every event of circle src into dst (those of originators keep(o)
-- accepts, when given), each identity once. Person numbers are per
-- originator per circle: where dst already numbers this originator's
-- people otherwise (your events from two guilds' logs), the records are
-- renumbered to dst's, so no enemy takes another's name.
local function Merge(src, dst, keep)
    for _, so in ipairs(src.origins) do
        if not keep or keep(so) then
            local o = Origin(dst, so.name, so.install)
            local map, same = {}, true
            local ns_ = {}
            for n in pairs(so.pmap) do ns_[#ns_ + 1] = n end
            table.sort(ns_)
            for _, n in ipairs(ns_) do
                local dpi = Intern(dst, src.people[so.pmap[n]])
                local m = (o.pmap[n] == dpi and n) or o.rev[dpi]
                if not m then
                    m = o.pmap[n] and o.maxPerson + 1 or n
                    SetPerson(o, m, dpi)
                end
                map[n] = m
                if m ~= n then same = false end
            end
            if so.foldRaw and not o.foldRaw then SetFold(dst, o, so.foldRaw) end
            for session, last in pairs(so.closed) do
                if (o.closed[session] or 0) < last then o.closed[session], dst.meta = last, true end
            end
            for session, recs in pairs(so.sess) do
                for num, rec in pairs(recs) do
                    if not Held(o, session, num) then
                        if not same then
                            -- renumbered only when it names someone; unreadable ones stay behind
                            local e = P.Unpack(rec, session)
                            if not e or e.unknown then rec = nil stats.unmapped = stats.unmapped + 1
                            elseif e.person and map[e.person] ~= e.person then rec = Renumber(rec, session, map[e.person] or 0) end
                        end
                        if rec then Put(dst, o, session, num, rec, so.times[session][num]) end
                    end
                end
            end
            o.cls, o.lvl = o.cls or so.cls, o.lvl or so.lvl
        end
    end
end
Log.Merge = Merge

-- A renamed guild: the old log carries over when at least two others
-- (not you, nor any character of this account) are in it and at least
-- RENAME_SHARE of them are on the new roster. 3.8.6 counted you too, so
-- you and one other in a small guild's log read as "renamed" and the
-- other's events crossed into your new guild. When unsure, nothing carries.
-- The old one is copied, not moved: it stays as it was.
local function MaybeCarry(old)
    local ok, src = pcall(Load, old)
    if not ok then return end
    local names, on, total = {}, 0, 0
    local roster, me = Roster(), Norm(MyName())
    for _, o in ipairs(src.origins) do
        if not names[o.norm] and not src.forgot[o.norm] and o.norm ~= me and not Mine(o)
            and store.chars[o.norm] == nil then
            names[o.norm], total = true, total + 1
            if roster[o.norm] then on = on + 1 end
        end
    end
    if total >= 2 and on >= Log.RENAME_SHARE * total then
        Merge(src, cur)
        store.circles[old].carried = cur.id
        return true
    end
end

---------------------------------------------------------------------------
-- Closed sessions. A session is closed when its originator says so: at
-- the next login, a session of your own in the log (the last one, saved
-- whole at logout, or one adopted back from guildmates after a crash) is
-- closed at the newest number held. Guildmates learn closures from Have
-- and from Events messages and keep the highest heard. Only closed,
-- fully held sessions fold: a fold can't otherwise tell a session that
-- ended from one with events still to come.
---------------------------------------------------------------------------

local function IsOwn(o)
    return o.norm == Norm(MyName()) and (o.install == store.install or o.install == "seed")
end

local function Close(c, o, session, last)
    if type(last) ~= "number" or last < 1 or (o.closed[session] or 0) >= last then return end
    o.closed[session], c.meta, o.changes, c.changes = last, true, o.changes + 1, c.changes + 1
end

-- Close every own session but this one at the newest number held.
local function CloseOwn(c)
    for _, o in ipairs(c.origins) do
        if IsOwn(o) then
            for s, recs in pairs(o.sess) do
                if s ~= state.session then
                    local top = 0
                    for num in pairs(recs) do if num > top then top = num end end
                    Close(c, o, s, top)
                end
            end
        end
    end
end
Log.CloseOwn = function() if cur then CloseOwn(cur) end if allies then pcall(CloseOwn, allies) end end

-- A closure heard from a guildmate (Have, Events).
function Log.Close(key, session, last)
    local o = cur and cur.byKey[key]
    if o and type(session) == "number" then Close(cur, o, session, last) end
end
function Log.Closed(key, session)
    local o = cur and cur.byKey[key]
    return o and o.closed[session] or nil
end

-- Your newest closed session (not the seed) and its last number, or 0, 0.
local function MyClosed()
    if not cur then return 0, 0 end
    local o = cur.byKey[Key(MyName(), store.install)]
    local best, last = 0, 0
    if o then for s, l in pairs(o.closed) do if s ~= state.session and s > best then best, last = s, l end end end
    return best, last
end

-- Your class and level on your own originator (3.9.0), from the client.
local function Looks(c, o)
    local _, _, cls = pcall(UnitClass or function() end, "player")
    local okL, lv = pcall(UnitLevel or function() end, "player")
    if type(cls) == "string" and cls ~= "" and not Secret(cls) and o.cls ~= cls then o.cls, c.meta = cls, true end
    if okL and type(lv) == "number" and lv > 0 and not Secret(lv) and o.lvl ~= lv then o.lvl, c.meta = lv, true end
end

-- Guildmates' class and level from the roster (3.9.0), so a former guild's
-- rows keep them. Every originator of that name (their seed too).
function Log.NoteRoster()
    if not (cur and ns.Ledger and ns.Ledger.Roster) then return end
    local info = {}
    for _, r in ipairs(ns.Ledger.Roster()) do if r[1] then info[Norm(r[1])] = r end end
    for _, o in ipairs(cur.origins) do
        local r = info[o.norm]
        if r then
            if type(r[4]) == "string" and r[4] ~= "" and o.cls ~= r[4] then o.cls, cur.meta = r[4], true end
            if type(r[3]) == "number" and r[3] > 0 and o.lvl ~= r[3] then o.lvl, cur.meta = r[3], true end
        end
    end
end

local function OwnCapped(c, day)
    local o = c and c.byKey[Key(MyName(), store.install)]
    return o ~= nil and (o.perDay[day] or 0) >= Log.DAY_CAP
end

-- One of your events filed in circle c under session, num: the person is
-- numbered in c (numbers are per originator per circle).
local function FileOwn(c, f, session, num)
    local o = Own(c)
    -- a battleground match summary (3.9.0, BattleShare.lua), or a queue's
    -- wait (3.11, kind "Q"): no person
    if f.kind == "B" or f.kind == "Q" then
        local e = setmetatable({ num = num }, { __index = f })
        local rec = f.kind == "Q" and P.PackQueue(e, session) or P.PackMatch(e, session)
        if rec then Put(c, o, session, num, rec, f.t) Looks(c, o) end
        return
    end
    local person = 0
    local p = f.person
    if p and (p.name or p.class) then
        local pi = Intern(c, P.Person(p))
        person = o.rev[pi]
        if not person then person = o.maxPerson + 1 SetPerson(o, person, pi) end
    end
    local e = { num = num, t = f.t, kind = f.kind, shared = f.shared, pvp = f.pvp, person = person,
        map = f.map, x = f.x, y = f.y, lv = f.lv, tier = f.tier, feat = f.feat, streak = f.streak,
        how = f.how, cause = f.cause, ckind = f.ckind, place = f.place }
    Put(c, o, session, num, f.kind == "W" and P.PackWilds(e, session) or P.Pack(e, session), f.t)
    Looks(c, o)
end

-- Your own log runs with either switch on (3.9.0): guild sharing, or
-- sharing with allies. The guild's circle is written only with the first.
local function AlliesOn() return ns.cfg ~= nil and ns.cfg.allyShare ~= false end
local function LogOn() return ns.cfg ~= nil and (ns.cfg.share or AlliesOn()) and true or false end
Log.AlliesOn, Log.On = AlliesOn, LogOn

local function AlliesFailed(err)
    if allies then state.broken[allies.id] = true end
    allies = nil
    Print("your own war log stopped for this session; the guild's goes on: " .. tostring(err))
end

-- Filed in every open circle with the same session and number; when any of
-- them is at the day's cap, in none (so no circle has a gap).
local function MintNow(f)
    local day = P.DayOf(f.t)
    local guild = ns.cfg and ns.cfg.share and cur or nil
    if OwnCapped(guild, day) or OwnCapped(allies, day) then stats.capped = stats.capped + 1 return end
    state.num = state.num + 1
    local session, num = state.session, state.num
    if guild then FileOwn(guild, f, session, num) end
    if allies then
        local ok, err = pcall(FileOwn, allies, f, session, num)
        if not ok then AlliesFailed(err) end
    end
    return session, num
end

-- Raise s past every session of yours (this character, this install) that
-- circle c holds or has folded or closed: an id is never used twice.
local function PastMine(c, s)
    if not c then return s end
    local me = Norm(MyName())
    for _, o in ipairs(c.origins) do
        if o.norm == me and o.install == store.install then
            for _, t in ipairs({ o.sess, o.closed, o.foldTo }) do
                for x in pairs(t) do if x >= s then s = x + 1 end end
            end
        end
    end
    return s
end

-- Your session's share in circle c ends now: closed at its newest number.
local function EndHere(c)
    local o = c and c.byKey[Key(MyName(), store.install)]
    local recs = o and o.sess[state.session]
    if not recs then return end
    local top = 0
    for num in pairs(recs) do if num > top then top = num end end
    Close(c, o, state.session, top)
end

-- The first run of your own circle: your events from every guild log of
-- this faction on the account (and the open one, when given in place of
-- its saved copy), each identity once.
local function Fill(a, faction, open)
    for id, sv in pairs(store.circles) do
        if type(sv) == "table" and sv.kind == "guild" and sv.faction == faction and not state.broken[id]
            and id ~= (open and open.id) then
            local ok, src = pcall(Load, id)
            if ok then Merge(src, a, Mine) end
        end
    end
    a.filled = true
end

-- Your seed, into your own circle, for a character that has none anywhere
-- and no events yet (with events, a seed would count them twice).
local function SeedMine(a)
    if not (LogOn() and ns.LogSeed) then return end
    local me = MyName()
    if a.byKey[Key(me, "seed")] then return end
    local o = a.byKey[Key(me, store.install)]
    if o and (next(o.sess) or o.foldRaw) then return end
    ns.LogSeed.Run(a)
end

-- Your past deaths to the wilds, into circle c once (3.9.0): the cutoff
-- is the session's start at the first run, saved (chars[name].wseed = { at, c = { [circle id]
-- = true } }), so every circle gets the same events under the same ids.
local function SeedWilds(c)
    if not (c and LogOn() and ns.LogSeed and ns.LogSeed.RunWilds) then return end
    local ch = CharEntry()
    local w = type(ch.wseed) == "table" and ch.wseed or nil
    -- the session's start: this session's deaths are minted (pending or live), never seeded
    if not w then w = { at = state.session, c = {} } ch.wseed = w end
    w.c = type(w.c) == "table" and w.c or {}
    if w.c[c.id] then return end
    ns.LogSeed.RunWilds(c, w.at)
    w.c[c.id] = true
end

local function OpenAllies()
    if allies then return end
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    local id = "allies:" .. faction
    if state.broken[id] then return end
    local ok, a = pcall(Load, id)
    if not ok then
        state.broken[id] = true
        Print("your own war log couldn't be read; it's left as it was: " .. tostring(a))
        return
    end
    if not a.filled then
        local okF, err = pcall(Fill, a, faction, cur)
        if not okF then state.broken[id] = true Print("your own war log couldn't be filled: " .. tostring(err)) return end
    end
    allies = a
end

-- Guilds this character has been in (3.9.0): first and last seen.
function NoteGuild(id)
    if not (id and store) then return end
    local ch = CharEntry()
    ch.guilds = type(ch.guilds) == "table" and ch.guilds or {}
    local g = type(ch.guilds[id]) == "table" and ch.guilds[id] or {}
    local now = Now()
    g[1], g[2] = g[1] or now, now
    ch.guilds[id] = g
end

local function SetCircle(id)
    if state.decided and state.circleId == id then return end
    local was = state.decided
    -- a new guild, or none, mid-session: this session's share of the old one ends
    if was and cur then pcall(EndHere, cur) end
    state.circleId = id
    if cur then pcall(Log.Save) end
    cur, formers = nil, {}
    local okC, errC = pcall(CarryShortNames)
    if not okC then Print("the guild log couldn't move your old entries to your full name: " .. tostring(errC)) end
    local ch = CharEntry()
    if type(ch.last) == "string" and ch.last ~= id then -- the guild you were in before 3.9.0 kept a record
        ch.guilds = type(ch.guilds) == "table" and ch.guilds or {}
        ch.guilds[ch.last] = ch.guilds[ch.last] or {}
    end
    if id and not state.broken[id] then
        local ok, c = pcall(Load, id)
        if ok then
            cur = c
        else
            state.broken[id] = true
            Print("the guild log couldn't be read; it's left as it was and starts empty this session: " .. tostring(c))
        end
    end
    OpenAllies()
    -- the circles your events go to have changed: a new session, numbered
    -- from 1, so neither circle has a gap (3.8.6 went on counting)
    if was then
        if allies then pcall(EndHere, allies) end
        state.session, state.num = math.max(Now(), state.session + 1), 0
    end
    if cur then
        local last = ch.last
        if type(last) == "string" and last ~= id and store.circles[last] and not store.circles[last].carried
            and last:match("^(%w+:[^:]*):") == id:match("^(%w+:[^:]*):") then
            MaybeCarry(last)
        end
    end
    -- a session already in a log (a clock gone back): never reuse it
    if state.num == 0 then
        state.session = PastMine(cur, state.session)
        local okP, s = pcall(PastMine, allies, state.session)
        if okP then state.session = s end
    end
    if cur then
        if ch.seed == nil and ns.cfg and ns.cfg.share and ns.LogSeed then
            local okS, err = pcall(ns.LogSeed.Run, cur)
            if okS then
                ch.seed, ch.seedCircle = Log.SEED, id
            else
                Print("the guild log couldn't add your past kills: " .. tostring(err))
                ch.seed = false
            end
        end
        local okW, errW = pcall(SeedWilds, cur)
        if not okW then Print("the guild log couldn't add your past deaths to the wilds: " .. tostring(errW)) end
        CloseOwn(cur)
        pcall(Log.NoteRoster)
        local own = cur.byKey[Key(MyName(), store.install)]
        if own then pcall(Looks, cur, own) end
    elseif not id and ch.seed == nil then
        ch.seed = 0 -- no guild at first run: nothing to seed (decision 3)
    end
    if allies then
        local okA, err = pcall(function()
            if cur then Merge(cur, allies, Mine) end
            SeedMine(allies)
            SeedWilds(allies)
            CloseOwn(allies)
        end)
        if not okA then AlliesFailed(err) end
    end
    if id or ch.last ~= nil then ch.last = id or false end
    NoteGuild(id)
    state.decided = true
    local pending = state.pending
    state.pending = {}
    if cur or allies then for _, f in ipairs(pending) do MintNow(f) end end
end
Log.SetCircle = SetCircle

-- Choose the circle once the guild is really known: a name and a loaded
-- roster. "No guild" only after three checks in a row, 10 s past login.
function Log.Decide()
    if not Root() then return end
    local inGuild = IsInGuild and IsInGuild()
    if inGuild then
        state.noGuild = 0
        local name = GetGuildInfo and GetGuildInfo("player")
        local n = GetNumGuildMembers and GetNumGuildMembers() or 0
        if type(name) == "string" and name ~= "" and not Secret(name) and type(n) == "number" and n > 0 then
            Log.SetCircle("guild:" .. (UnitFactionGroup("player") or "Neutral") .. ":" .. name)
        elseif GetTime() - state.lastRoster > 10 and C_GuildInfo and C_GuildInfo.GuildRoster then
            state.lastRoster = GetTime()
            pcall(C_GuildInfo.GuildRoster)
        end
    else
        state.noGuild = state.noGuild + 1
        if state.noGuild >= 3 and GetTime() - (state.loginAt or 0) >= 10 then Log.SetCircle(nil) end
    end
end

---------------------------------------------------------------------------
-- Minting your own events (Record.lua). Only with sharing on and outside
-- instances; before the guild is known they wait, unnumbered, and are
-- numbered when filed: in the guild's circle and your own (3.9.0: in your
-- own alone when there's no guild).
-- f: { map, x, y, t (server time; default now), person = { name, class,
-- race, guild }, lv, shared, pvp, tier, feat, streak }. kind "W" (3.9.0):
-- a death to the wilds, f: { map, x, y, lv (yours), how, cause, ckind,
-- place }, filed like the rest and never sent live. kind "B" (3.9.0): a
-- battleground match summary, f as LogPack.PackMatch's e (BattleShare.lua).
-- kind "Q" (3.11): a battleground queue's wait, f as LogPack.PackQueue's e.
---------------------------------------------------------------------------

function Log.Mint(kind, f)
    local cfg, S = ns.cfg, ns.S
    if not LogOn() or (S and S.inInstance) or not Root() then return end
    f.kind, f.t = kind, f.t or Now()
    if not state.decided then
        if #state.pending < 200 then state.pending[#state.pending + 1] = f end
        return
    end
    if cur or allies then return MintNow(f) end
end

---------------------------------------------------------------------------
-- What the exchange uses
---------------------------------------------------------------------------

function Log.Active()
    if state.trust then return cur ~= nil and AlliesOn() end -- inside InAllies
    return cur ~= nil and ns.cfg ~= nil and ns.cfg.share and true or false
end
function Log.Circle() return cur and cur.id or nil end
-- You as an originator: name, install ID, this session, its newest number.
function Log.Me() return MyName(), store and store.install, state.session, state.num end
-- Your newest closed session (not this one, not the seed) and its last number, or 0, 0.
function Log.MyClosed() return MyClosed() end

local function Visible(o) return not cur.forgot[o.norm] end

-- File received events. circle: the circle the message named; name and
-- install: the originator; session; records: packed events run together;
-- people: packed entries ("n entry ..."), or nil; from: who sent it (the
-- originator, or else it's a relay). Returns the number filed, or nil and
-- why: "off", "circle", "forgotten", "stranger", "corrupt".
-- May events of this originator be filed, from this sender? Returns true
-- and the originator (nil if new), or nil and why.
function Log.Admit(circle, name, install, from)
    if not Log.Active() then stats.off = stats.off + 1 return nil, "off" end
    if circle ~= cur.id then stats.circle = stats.circle + 1 return nil, "circle" end
    if type(name) ~= "string" or name == "" or type(install) ~= "string" or install == "" then
        stats.corrupt = stats.corrupt + 1 return nil, "corrupt"
    end
    local norm, key = Norm(name), Key(name, install)
    if cur.forgot[norm] then stats.forgotten = stats.forgotten + 1 return nil, "forgotten" end
    local o = cur.byKey[key]
    if not o and Norm(from) ~= norm and not state.trust then -- allies: AlliesSync checked the sender
        local known = false
        for _, x in ipairs(cur.origins) do if x.norm == norm then known = true break end end
        if not known and not Roster()[norm] then stats.stranger = stats.stranger + 1 return nil, "stranger" end
    end
    return true, o
end

function Log.File(circle, name, install, session, records, people, from)
    if type(session) ~= "number" or session < 1 or session ~= floor(session) then
        if Log.Active() then stats.corrupt = stats.corrupt + 1 return nil, "corrupt" end
    end
    local ok, o = Log.Admit(circle, name, install, from)
    if not ok then return nil, o end
    local recs = P.Split(records)
    local ppl = {}
    if people and people ~= "" then ppl = P.SplitPeople(people) end
    if not recs or not ppl then stats.corrupt = stats.corrupt + 1 return nil, "corrupt" end
    for _, rec in ipairs(recs) do
        local text, ver = P.Head(rec, 1)
        if (ver == P.EV or ver == P.WILDS or ver == P.MATCH or ver == P.QUEUE) and not P.Unpack(text, session) then
            stats.corrupt = stats.corrupt + 1 return nil, "corrupt"
        end
    end
    o = o or Origin(cur, name, install)
    for n, entry in pairs(ppl) do
        if not o.pmap[n] then SetPerson(o, n, Intern(cur, entry)) end
    end
    local now, filed = Now(), 0
    for _, rec in ipairs(recs) do
        local _, _, num, dt = P.Head(rec, 1)
        local t = session + dt
        local day = P.DayOf(t)
        if t > now + Log.AHEAD then
            stats.ahead = stats.ahead + 1
        elseif Held(o, session, num) then
            stats.dup = stats.dup + 1
        elseif (o.perDay[day] or 0) >= Log.DAY_CAP then
            stats.capped = stats.capped + 1
        else
            Put(cur, o, session, num, rec, t)
            filed = filed + 1
            if Log.onPut then Log.onPut(session, rec, t) end -- 3.9.0: AlliesSync's haze
        end
    end
    stats.filed = stats.filed + filed
    return filed
end

-- Sorted run list { a1, b1, a2, b2, ... } of the numbers held in detail
-- (only those keep(num) accepts, when given).
local function Runs(recs, keep)
    local nums = {}
    for n in pairs(recs) do if not keep or keep(n) then nums[#nums + 1] = n end end
    table.sort(nums)
    local out = {}
    for _, n in ipairs(nums) do
        if #out > 0 and out[#out] == n - 1 then out[#out] = n
        else out[#out + 1] = n out[#out + 1] = n end
    end
    return out
end

---------------------------------------------------------------------------
-- Buckets (the exchange): every event held in detail falls in the UTC day
-- it happened, or bucket 0 when that day is older than minDay; folds and
-- seed bases are in bucket 0 too. Two players compare a digest of their
-- buckets first and then send Have only for the buckets that differ, so a
-- large guild's whole Have never has to cross.
---------------------------------------------------------------------------

local function BucketOf(t, minDay)
    local d = P.DayOf(t)
    if minDay and d < minDay then return 0 end
    return d
end
Log.BucketOf = BucketOf

-- { { bucket, count, sum }, ... } newest bucket first, bucket 0 last.
function Log.Digest(minDay)
    local b = {}
    local function Add(k, x) local e = b[k] or { k, 0, 0 } b[k] = e e[2], e[3] = e[2] + 1, (e[3] + x) % P1 end
    if not cur then return {} end
    for _, o in ipairs(cur.origins) do
        if Visible(o) then
            for s, recs in pairs(o.sess) do
                local times = o.times[s]
                for num in pairs(recs) do Add(BucketOf(times[num], minDay), (IdHash(o, s, num))) end
            end
            for s, top in pairs(o.foldTo) do for num = 1, top do Add(0, (IdHash(o, s, num))) end end
            if o.seedBase then Add(0, (IdHash(o, 0, 0))) end
        end
    end
    local out = {}
    for _, e in pairs(b) do out[#out + 1] = e end
    table.sort(out, function(x, y) if (x[1] == 0) ~= (y[1] == 0) then return y[1] == 0 end return x[1] > y[1] end)
    return out
end
function Log.PackDigest(list)
    local out = { U(#list) }
    for _, e in ipairs(list) do out[#out + 1] = U(e[1]) .. U(e[2]) .. U(e[3]) end
    return concat(out)
end
function Log.UnpackDigest(str)
    local ok, list = pcall(function()
        local i, list = 1, {}
        local function N() local v v, i = P.RU(str, i) if not v then error("cut") end return v end
        for _ = 1, N() do list[#list + 1] = { N(), N(), N() } end
        if i ~= #str + 1 then error("trailing") end
        return list
    end)
    if ok then return list end
end

-- What you hold: { [originator key] = { n = name, id = install, f = its
-- fold mark (FoldMark) or nil, s = { [session] = { a1, b1, ... } },
-- c = { [session] = closed at } } }. set: only events in those buckets
-- (and the fold mark only with bucket 0); nil for everything.
local function HaveIn(set, minDay)
    local have = {}
    if not cur then return have end
    for _, o in ipairs(cur.origins) do
        if Visible(o) then
            local e = { n = o.name, id = o.install, f = (not set or set[0]) and FoldMark(o) or nil, s = {}, c = {} }
            local any = e.f ~= nil
            for session, recs in pairs(o.sess) do
                local times = o.times[session]
                local r = Runs(recs, set and function(n) return set[BucketOf(times[n], minDay)] end or nil)
                if #r > 0 then e.s[session], e.c[session], any = r, o.closed[session], true end
            end
            if any or not set then have[o.key] = e end
        end
    end
    return have
end
function Log.Have(set, minDay) return HaveIn(set, minDay) end

-- Have as text, and back (nil when malformed). Per session: closed at
-- (0: open), then the runs.
function Log.PackHave(have)
    local keys, out = {}, {}
    for k in pairs(have) do keys[#keys + 1] = k end
    table.sort(keys)
    out[1] = U(#keys)
    for _, k in ipairs(keys) do
        local e = have[k]
        local ss = {}
        for s in pairs(e.s) do ss[#ss + 1] = s end
        table.sort(ss)
        out[#out + 1] = P.Str(e.n) .. P.Str(e.id) .. U(e.f or 0) .. U(#ss)
        for _, s in ipairs(ss) do
            local r = e.s[s]
            out[#out + 1] = U(s) .. U(e.c and e.c[s] or 0) .. U(#r / 2)
            for i = 1, #r, 2 do out[#out + 1] = U(r[i]) .. U(r[i + 1] - r[i]) end
        end
    end
    return concat(out)
end
function Log.UnpackHave(str)
    local ok, have = pcall(function()
        local i, have = 1, {}
        local function N() local v v, i = P.RU(str, i) if not v then error("cut") end return v end
        local function T() local v v, i = P.RStr(str, i) if not v then error("cut") end return v end
        for _ = 1, N() do
            local name, id, f = T(), T(), N()
            local e = { n = name, id = id, f = f > 0 and f or nil, s = {}, c = {} }
            for _ = 1, N() do
                local s, cl, r = N(), N(), {}
                for _ = 1, N() do local a = N() r[#r + 1] = a r[#r + 1] = a + N() end
                e.s[s], e.c[s] = r, cl > 0 and cl or nil
            end
            have[Key(name, id)] = e
        end
        if i ~= #str + 1 then error("trailing") end
        return have
    end)
    if ok then return have end
end

-- Runs in a that aren't in b (both sorted run lists).
local function Minus(a, b)
    local out = {}
    for i = 1, #a, 2 do
        local lo, hi = a[i], a[i + 1]
        for j = 1, #(b or {}), 2 do
            if b[j + 1] < lo or b[j] > hi then -- apart
            elseif b[j] <= lo then lo = b[j + 1] + 1
            else
                out[#out + 1], out[#out + 2] = lo, b[j] - 1
                lo = b[j + 1] + 1
            end
            if lo > hi then break end
        end
        if lo <= hi then out[#out + 1], out[#out + 2] = lo, hi end
    end
    return out
end
Log.Minus = Minus

-- Against another player's Have: give = what you hold that they lack,
-- newest sessions first; want = what they hold that you lack. Each entry:
-- { key, n = name, id = install, session, from, to }; want also gets
-- { key, n, id, fold = true } where their fold is ahead of yours; folds
-- (third) lists the keys whose fold you hold ahead of theirs. set, minDay:
-- compare only those buckets (their Have was made for the same ones).
-- Closures in their Have are learned on the way.
function Log.Missing(their, set, minDay)
    local give, want, folds = {}, {}, {}
    if not cur or type(their) ~= "table" then return give, want, folds end
    for key, t in pairs(their) do
        local o = cur.byKey[key]
        if o then for s, cl in pairs(t.c or {}) do Close(cur, o, s, cl) end end
    end
    local mine = HaveIn(set, minDay)
    for key, e in pairs(mine) do
        local t = their[key]
        for session, runs in pairs(e.s) do
            if not (t and Covered(t.f, session)) then
                local r = Minus(runs, t and t.s[session])
                for i = 1, #r, 2 do
                    give[#give + 1] = { key = key, n = e.n, id = e.id, session = session, from = r[i], to = r[i + 1] }
                end
            end
        end
        if e.f and (not set or set[0]) and e.f > (t and t.f or 0) then folds[#folds + 1] = key end
    end
    for key, t in pairs(their) do
        local o = cur.byKey[key]
        if not (o and cur.forgot[o.norm]) and not cur.forgot[Norm(t.n)] then
            local edge = o and FoldMark(o)
            if t.f and (not edge or t.f > edge) then
                want[#want + 1] = { key = key, n = t.n, id = t.id, fold = true }
            end
            for session, runs in pairs(t.s) do
                if not Covered(edge, session) and not Covered(t.f, session) then
                    local r = Minus(runs, o and o.sess[session] and Runs(o.sess[session]) or nil)
                    for i = 1, #r, 2 do
                        want[#want + 1] = { key = key, n = t.n, id = t.id, session = session, from = r[i], to = r[i + 1] }
                    end
                end
            end
        end
    end
    local function Newest(a, b)
        if (a.session or 0) ~= (b.session or 0) then return (a.session or 0) > (b.session or 0) end
        if a.key ~= b.key then return a.key < b.key end
        return (a.from or 0) < (b.from or 0)
    end
    table.sort(give, Newest)
    table.sort(want, Newest)
    table.sort(folds)
    return give, want, folds
end

-- The numbers 1..top of one originator's session that you don't hold, as
-- runs (all of them for an originator you don't know).
function Log.Lacking(key, session, top)
    if not cur or type(top) ~= "number" or top < 1 then return {} end
    local o = cur.byKey[key]
    if o and cur.forgot[o.norm] then return {} end
    if not o then return { 1, top } end
    local f = o.foldTo[session]
    if f and f >= top then return {} end
    local held = o.sess[session] and Runs(o.sess[session]) or {}
    if f then table.insert(held, 1, f) table.insert(held, 1, 1) end
    return Minus({ 1, top }, held)
end

-- Sessions of an originator you hold in detail, newest first.
function Log.Sessions(key)
    local o = cur and cur.byKey[key]
    local out = {}
    if not o or not Visible(o) then return out end
    for s in pairs(o.sess) do out[#out + 1] = s end
    table.sort(out, function(a, b) return a > b end)
    return out
end

-- "count.sum1.sum2" over every identity held, detail and folded alike
-- (and seed bases).
function Log.Fingerprint()
    if not cur then return "0" end
    local a, b, n = cur.fp1, cur.fp2, cur.fpn
    local function Sub(o, s, num)
        local x, y = IdHash(o, s, num)
        a, b, n = (a - x) % P1, (b - y) % P2, n - 1
    end
    for _, o in ipairs(cur.origins) do
        if not Visible(o) then
            for s, recs in pairs(o.sess) do for num in pairs(recs) do Sub(o, s, num) end end
            for s, top in pairs(o.foldTo) do for num = 1, top do Sub(o, s, num) end end
            if o.seedBase then Sub(o, 0, 0) end
        end
    end
    return U(n) .. "." .. U(a) .. "." .. U(b)
end

-- The packed events of one originator's session, numbers from..to that
-- you hold, and the people entries they name ("n entry ..."). nil for an
-- originator you've forgotten or don't hold.
function Log.Events(key, session, from, to)
    local o = cur and cur.byKey[key]
    if not o or not Visible(o) then return nil end
    local recs = o.sess[session]
    if not recs then return "", "" end
    local nums, out, ppl = {}, {}, {}
    for num in pairs(recs) do
        if num >= (from or 1) and num <= (to or math.huge) then nums[#nums + 1] = num end
    end
    table.sort(nums)
    for _, num in ipairs(nums) do
        local rec = recs[num]
        out[#out + 1] = rec
        local e = P.Unpack(rec, session)
        if e and e.person and o.pmap[e.person] then ppl[e.person] = cur.people[o.pmap[e.person]] end
    end
    return concat(out), P.PackPeople(ppl)
end

-- One originator's fold, packed, or nil.
function Log.Fold(key)
    local o = cur and cur.byKey[key]
    return o and Visible(o) and o.foldRaw or nil
end

-- Forget a guildmate (every originator by that name): hidden from your
-- pages and never relayed or filed again. undo brings it back. Nothing is
-- deleted. Returns how many originators the name covers.
-- A first name alone ("Bob", as you'd type it) means the one guildmate
-- whose name begins with it, when there is just one.
local function Resolve(name)
    local norm = Norm(name)
    for _, o in ipairs(cur.origins) do if o.norm == norm then return norm end end
    if cur.forgot[norm] ~= nil then return norm end
    local found = ns.Roster and ns.Roster.Find and ns.Roster.Find(name)
    if found then return Norm(found) end
    local one
    for _, o in ipairs(cur.origins) do
        local first = tostring(o.name):match("^([^%s%-]+)[%s%-]")
        if first and Norm(first) == norm then
            if one and one ~= o.norm then return norm end
            one = o.norm
        end
    end
    return one or norm
end

function Log.Forget(name, undo)
    if not cur then return nil end
    local norm = Resolve(name)
    cur.forgot[norm] = (not undo) and true or nil
    cur.meta, cur.changes = true, cur.changes + 1
    local n = 0
    for _, o in ipairs(cur.origins) do if o.norm == norm then n = n + 1 o.changes = o.changes + 1 end end
    return n
end

-- Events held; originators (by name); holes (numbers missing below the
-- newest held, per session).
function Log.Status()
    local s = { circle = cur and cur.id, events = cur and cur.count or 0, names = 0, holes = 0, stats = stats,
        decided = state.decided, session = state.session, num = state.num }
    if not cur then return s end
    local names = {}
    for _, o in ipairs(cur.origins) do
        if Visible(o) then
            names[o.norm] = true
            for _, recs in pairs(o.sess) do
                local top, n = 0, 0
                for num in pairs(recs) do n = n + 1 if num > top then top = num end end
                s.holes = s.holes + top - n
            end
        end
    end
    for _ in pairs(names) do s.names = s.names + 1 end
    return s
end

---------------------------------------------------------------------------
-- For the pages: every visible originator's events, decoded. fn(o, e,
-- person) per event; folds through Log.Each's second callback.
---------------------------------------------------------------------------

local function PersonOf(c, o, n)
    local pi = n and o.pmap[n]
    return pi and P.ReadPerson(c.people[pi]) or nil
end

-- One originator's figures, cached until it changes.
local function OriginTally(c, o)
    if o.tally and o.tallyAt == o.changes then return o.tally end
    local t = { kills = 0, deaths = 0, ks = 0, victims = {}, lands = {}, hours = {}, first = nil, last = nil }
    for h = 0, 23 do t.hours[h] = 0 end
    local f = o.fold
    if f then
        t.kills, t.deaths, t.ks = f.kills, f.deaths, f.ks
        for m, v in pairs(f.maps) do t.lands[m] = { kills = v[1] - v[3], deaths = v[2] } end
        for h = 0, 23 do t.hours[h] = f.hours[h][1] - f.hours[h][2] end
    end
    for session, recs in pairs(o.sess) do
        for _, rec in pairs(recs) do
            local e = P.Unpack(rec, session)
            if e and not e.unknown then
                if not t.first or e.t < t.first then t.first = e.t end
                if not t.last or e.t > t.last then t.last = e.t end
                local land = e.map and (t.lands[e.map] or { kills = 0, deaths = 0 })
                if land then t.lands[e.map] = land end
                if e.kind == "K" then
                    t.kills = t.kills + 1
                    if e.shared then t.ks = t.ks + 1
                    else
                        if land then land.kills = land.kills + 1 end
                        local h = P.HourOf(e.t)
                        t.hours[h] = t.hours[h] + 1
                    end
                    local p = PersonOf(c, o, e.person)
                    if p then
                        t.victims[#t.victims + 1] = { n = p.name and (p.name:gsub("%-.*$", "")), f = p.name, c = p.class, t = e.t }
                    end
                elseif e.kind == "D" then
                    t.deaths = t.deaths + 1
                    if land then land.deaths = land.deaths + 1 end
                end
            end
        end
    end
    table.sort(t.victims, function(a, b) return a.t > b.t end)
    for i = #t.victims, Log.VICTIMS + 1, -1 do t.victims[i] = nil end
    o.tally, o.tallyAt = t, o.changes
    return t
end

-- A circle's figures for the pages: names = { [norm] = { name, kills
-- (every kill credited, shared ones too), deaths, ks, victims, class,
-- level (3.9.0, from the log) } }, lands = { [map] = { kills, deaths } }
-- and hours = { [UTC hour] = kills }, both without shared-marked kills;
-- first and last = the earliest and newest event.
local function TallyOf(c)
    local T = { names = {}, lands = {}, hours = {}, first = nil, last = nil }
    for h = 0, 23 do T.hours[h] = 0 end
    for _, o in ipairs(c.origins) do
        if not c.forgot[o.norm] then
            local t = OriginTally(c, o)
            local r = T.names[o.norm]
            if not r then
                r = { name = o.name, kills = 0, deaths = 0, ks = 0, victims = {} }
                T.names[o.norm] = r
            end
            r.kills, r.deaths, r.ks = r.kills + t.kills, r.deaths + t.deaths, r.ks + t.ks
            r.class, r.level = r.class or o.cls, math.max(r.level or 0, o.lvl or 0)
            if r.level == 0 then r.level = nil end
            for _, v in ipairs(t.victims) do r.victims[#r.victims + 1] = v end
            for m, land in pairs(t.lands) do
                local L = T.lands[m] or { kills = 0, deaths = 0 }
                T.lands[m] = L
                L.kills, L.deaths = L.kills + land.kills, L.deaths + land.deaths
            end
            for h = 0, 23 do T.hours[h] = T.hours[h] + t.hours[h] end
            if t.first and (not T.first or t.first < T.first) then T.first = t.first end
            if t.last and (not T.last or t.last > T.last) then T.last = t.last end
        end
    end
    for _, r in pairs(T.names) do
        table.sort(r.victims, function(a, b) return a.t > b.t end)
        for i = #r.victims, Log.VICTIMS + 1, -1 do r.victims[i] = nil end
    end
    return T
end

-- The guild pages' figures: the open guild's; nil when the log is off or
-- there's no circle.
function Log.Tally()
    if not Log.Active() then return nil end
    return TallyOf(cur)
end

-- A former guild's figures, read from its saved log and never written,
-- sent or opened (3.9.0): { T = TallyOf, name }, or nil. Read once while
-- the circle stays closed.
function Log.Former(id)
    if not (Root() and type(id) == "string") or id == state.circleId then return nil end
    local sv = store.circles[id]
    if type(sv) ~= "table" or sv.kind ~= "guild" then return nil end
    local f = formers[id]
    if f == nil then
        local ok, c = pcall(Load, id)
        f = ok and { T = TallyOf(c), name = sv.name, id = id } or false
        formers[id] = f
    end
    return f or nil
end

-- The guilds of your faction this character was in and isn't now, with a
-- log on the account, newest first: { id, name, riders, first, last }.
-- From its record (guilds, seedCircle, last) and from the logs that hold
-- this character's own events. A renamed guild (carried) is the same one.
function Log.Formers()
    local out = {}
    if not Root() then return out end
    local faction = (UnitFactionGroup and UnitFactionGroup("player")) or "Neutral"
    local me = Norm(MyName())
    local ch, ids = store.chars[me], {}
    if type(ch) == "table" then
        for id in pairs(type(ch.guilds) == "table" and ch.guilds or {}) do ids[id] = true end
        for _, id in ipairs({ ch.seedCircle or false, ch.last or false }) do if type(id) == "string" then ids[id] = true end end
    end
    for id, sv in pairs(store.circles) do
        for _, so in ipairs(type(sv) == "table" and type(sv.o) == "table" and sv.o or {}) do
            if type(so) == "table" and Norm(so.n) == me and (so.id == store.install or so.id == "seed") then ids[id] = true break end
        end
    end
    local here = state.circleId
    for id in pairs(ids) do
        local sv = store.circles[id]
        if type(sv) == "table" and sv.kind == "guild" and sv.faction == faction -- Former: never the one you're in
            and not (here and sv.carried == here) then
            local f = Log.Former(id)
            if f then
                local n = 0
                for _ in pairs(f.T.names) do n = n + 1 end
                out[#out + 1] = { id = id, name = sv.name or id, riders = n, first = f.T.first, last = f.T.last }
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.last or 0) ~= (b.last or 0) then return (a.last or 0) > (b.last or 0) end
        return a.id < b.id
    end)
    return out
end

-- The guild you're in, as a circle id ("guild:<faction>:<name>"), once
-- decided, even when its log couldn't be read; nil with no guild. Guild
-- pins are stamped with it (3.9.0).
function Log.GuildId() return state.decided and state.circleId or nil end

---------------------------------------------------------------------------
-- Folding past the detail window (phase 3; tested, nothing calls it yet).
-- Per originator, a fixed UTC week at a time (a session belongs to the
-- week it started in), oldest first, each week folded onto the fold of
-- the weeks before it. A week folds only when it ended before cutoff and
-- every session in it is closed and held whole (1 to its closed number,
-- nothing more) with every event of a known version. Folding the same
-- events therefore gives the same bytes whoever does it and on whatever
-- day: the per-enemy cut is made at the same week boundaries for everyone.
-- The first week that can't fold stops that originator's folding. A seed
-- originator folds only on top of its seed fold.
---------------------------------------------------------------------------

local function WeekReady(o, sessions)
    local events = {}
    for _, s in ipairs(sessions) do
        local recs, last, n = o.sess[s], o.closed[s], 0
        if not last then return nil end
        for num, rec in pairs(recs) do
            n = n + 1
            if num > last then return nil end
            local e = P.Unpack(rec, s)
            if not e or e.unknown or e.ver ~= P.EV then return nil end -- a wilds death: the week stays in detail
            e.session = s
            events[#events + 1] = e
        end
        if n ~= last then return nil end
    end
    table.sort(events, function(a, b)
        if a.session ~= b.session then return a.session < b.session end
        return a.num < b.num
    end)
    return events
end

function Log.FoldBefore(cutoff)
    if not cur then return 0 end
    cutoff = cutoff or (P.DayOf(Now()) - Log.WINDOW_DAYS) * 86400
    local folded = 0
    for _, o in ipairs(cur.origins) do
        if o.install ~= "seed" or o.fold then
            local mark = FoldMark(o) or 1
            local weeks, list = {}, {}
            for s in pairs(o.sess) do
                local w = WeekOf(s)
                if w + 2 > mark then
                    if not weeks[w] then weeks[w] = {} list[#list + 1] = w end
                    table.insert(weeks[w], s)
                end
            end
            table.sort(list)
            for _, w in ipairs(list) do
                if (w + 1) * Log.WEEK > cutoff then break end
                table.sort(weeks[w])
                local events = WeekReady(o, weeks[w])
                if not events then break end
                local f = P.FoldEvents(events, function(n) return PersonOf(cur, o, n) end, o.fold)
                SetFold(cur, o, P.PackFold(f))
                DropCovered(cur, o)
                folded = folded + #events
            end
        end
    end
    return folded
end

-- A fold received from a guildmate (an Events message's sibling, "F"):
-- taken only when it reaches further than yours, and the detail it covers
-- goes. Returns true when taken, or nil and why (as Log.File).
function Log.FileFold(circle, name, install, raw, from)
    local ok, o = Log.Admit(circle, name, install, from)
    if not ok then return nil, o end
    local f = P.UnpackFold(raw)
    if not f or f.unknown then stats.corrupt = stats.corrupt + 1 return nil, "corrupt" end
    local probe = { foldRaw = raw, foldTo = {} }
    for _, cv in ipairs(f.covers) do probe.foldTo[cv[1]] = cv[2] end
    if (FoldMark(probe) or 0) <= (o and FoldMark(o) or 0) then stats.dup = stats.dup + 1 return false end
    o = o or Origin(cur, name, install)
    SetFold(cur, o, raw)
    DropCovered(cur, o)
    return true
end

-- For tests and the seed: the open circle in memory.
function Log.Mem() return cur end
-- The circles a Ledger view reads (3.9.0, LedgerCircle.lua), in memory,
-- never written: "guild" the open guild's, "allies" your own circle
-- (your characters, and allies from step 4), "all" both. Empty when the
-- log is off.
function Log.Circles(view)
    local out = {}
    if not LogOn() then return out end
    if (view == "guild" or view == "all") and cur and ns.cfg.share then out[#out + 1] = cur end
    if (view == "allies" or view == "all") and allies then out[#out + 1] = allies end
    return out
end

-- Run fn(...) with your own circle (allies:<faction>) as the one the
-- exchange's functions mean (3.9.0, AlliesSync.lua): Events, Have,
-- Missing, Lacking, File, Fold, Close... then the guild's again. File
-- admits any originator here: the caller has checked the sender is an
-- accepted ally and the originator theirs. Returns fn's results, or nil
-- when your circle isn't open; an error is raised after the guild's
-- circle is back.
function Log.InAllies(fn, ...)
    if not allies then return nil end
    local was, trusted = cur, state.trust
    cur, state.trust = allies, true
    local res = { pcall(fn, ...) }
    cur, state.trust = was, trusted
    if not res[1] then error(res[2], 0) end
    return unpack(res, 2, table.maxn(res))
end

-- What circle cur holds of the originators keep(o) accepts, as Have
-- (Log.Have's shape, every bucket): for an ally, what you hold of theirs.
function Log.HaveOf(keep)
    local have = {}
    if not cur then return have end
    for _, o in ipairs(cur.origins) do
        if Visible(o) and keep(o) then
            local e = { n = o.name, id = o.install, f = FoldMark(o), s = {}, c = {} }
            for session, recs in pairs(o.sess) do e.s[session], e.c[session] = Runs(recs), o.closed[session] end
            have[o.key] = e
        end
    end
    return have
end

-- "count.sum1.sum2" over the originators keep(o) accepts in circle cur
-- (detail, folds and seed bases), as Log.Fingerprint: for an ally, what
-- you'd send them, or what you hold of theirs (AlliesSync.lua).
function Log.FingerprintOf(keep)
    local a, b, n = 0, 0, 0
    if not cur then return "0" end
    for _, o in ipairs(cur.origins) do
        if Visible(o) and keep(o) then
            local function Add(s, num)
                local x, y = IdHash(o, s, num)
                a, b, n = (a + x) % P1, (b + y) % P2, n + 1
            end
            for s, recs in pairs(o.sess) do for num in pairs(recs) do Add(s, num) end end
            for s, top in pairs(o.foldTo) do for num = 1, top do Add(s, num) end end
            if o.seedBase then Add(0, 0) end
        end
    end
    return U(n) .. "." .. U(a) .. "." .. U(b)
end

-- A switch your events go by changed (guild sharing, sharing with
-- allies): this session's share ends in both circles and a new session
-- starts, numbered from 1, so neither circle ever has a gap (3.9.0).
function Log.SwitchChanged()
    if not (state.decided and store) then return end
    if cur then pcall(EndHere, cur) end
    if allies then pcall(EndHere, allies) end
    if state.num > 0 then state.session, state.num = math.max(Now(), state.session + 1), 0 end
end
Log.PersonOf = PersonOf
-- For tests: your own circle in memory. Nothing else may use it in this
-- step: it is never sent, answered for or counted by the exchange.
function Log.OwnCircle() return allies end
Log.Put, Log.Origin, Log.Intern, Log.SetPerson, Log.SetFold, Log.Held = Put, Origin, Intern, SetPerson, SetFold, Held

---------------------------------------------------------------------------
-- Events: its own frame, so Events.lua needs nothing. The circle is
-- checked every 2 s (cheap) and on guild events.
---------------------------------------------------------------------------

local frame = CreateFrame("Frame")
for _, ev in ipairs({ "PLAYER_LOGIN", "PLAYER_GUILD_UPDATE", "GUILD_ROSTER_UPDATE", "PLAYER_LOGOUT" }) do
    frame:RegisterEvent(ev)
end
frame:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        state.loginAt = GetTime()
        if state.num == 0 then state.session = Now() end -- the session is the login
        C_Timer.NewTicker(2, function() pcall(Log.Decide) end)
    elseif event == "PLAYER_LOGOUT" then
        local ok, err = pcall(Log.Save)
        if not ok then Print("couldn't save the guild log: " .. tostring(err)) end
    elseif state.loginAt then
        pcall(Log.Decide)
        if event == "GUILD_ROSTER_UPDATE" and GetTime() - (state.noted or -1000) > 60 then
            state.noted = GetTime()
            pcall(Log.NoteRoster)
        end
    end
end)

ns.Log = Log
