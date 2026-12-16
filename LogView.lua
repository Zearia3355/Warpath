-- Warpath: LogView
-- What the player sees of the guild war log (Log.lua; docs/design/
-- guild-sync-plan.md, "What the player sees"): read-only queries, cached
-- until the log changes. Nothing here writes to the log or saved data.
--
--   LogView.Pins(mapID)      guildmates' kills and deaths of the last 3 days
--                            on that map, shaped like z.gmarks entries, for
--                            Map.lua to draw as guild pins
--   LogView.Time(id)         when the log says event `id` happened (nil if
--                            it isn't held in the map's window)
--   LogView.Near(mapID, x, y, radius, since)
--                            guildmates' kills and deaths within radius grid
--                            cells (C.SW x C.SH, as Ground.lua's RADIUS) of a
--                            spot, since a time: log events and guild pins,
--                            each event once; for the ground warnings
--
-- Left out everywhere: your own events (they're your own marks), forgotten
-- guildmates, kills marked shared (another guildmate's report of that enemy
-- came first, so it's already pinned or counted), and anything with sharing
-- off. Pins also leave out an event whose pin already came live (z.gmarks).
--
-- Fast on a large log: an event's time is held beside its packed record,
-- so only events inside the window are ever unpacked, and each once (kept
-- decoded until it leaves every window asked for).
local ADDON, ns = ...
local C = ns.C
local floor = math.floor

local LV = {}
local WINDOW = C.GPIN_FULL + C.GPIN_FADE -- a guild pin's whole life
LV.WINDOW = WINDOW

local memo = {}  -- [origin key] = { [session] = { [num] = decoded event or false } }
local scans = {} -- [name] = { changes, circle, me, cutoff, byMap, byId, names }
local picks = {} -- [mapID] = { scan, gmarks, last, list } (Pins after the live-pin check)

local function Norm(s) return ns.Log.Norm(s) end
local function Short(name) return (tostring(name or ""):gsub("%-.*$", "")) end

-- The fields a pin needs, read in place: version 1's layout (LogPack.lua's
-- header) up to y, without copying the record or reading the rest. Records
-- were checked whole when they were filed. Any other version goes through
-- LogPack.Unpack, so a format this file doesn't know is never misread.
local function Peek(rec, session)
    local P = ns.LogPack
    if P.EV ~= 1 then return P.Unpack(rec, session) end
    local RU = P.RU
    local _, i = RU(rec, 1)
    local ver, num, dt, flags, person, map, x, y
    if not i then return nil end
    ver, i = RU(rec, i)
    if ver ~= 1 then return P.Unpack(rec, session) end
    num, i = RU(rec, i) if not num then return nil end
    dt, i = P.RS(rec, i) if not dt then return nil end
    flags, i = RU(rec, i) if not flags or flags > 7 then return nil end
    person, i = RU(rec, i) if not person then return nil end
    map, i = RU(rec, i) if not map then return nil end
    x, i = P.RF(rec, i, 2) if not x then return nil end
    y = P.RF(rec, i, 2) if not y then return nil end
    return { t = session + dt, kind = flags % 2 == 1 and "D" or "K", shared = floor(flags / 2) % 2 == 1 or nil,
        person = person > 0 and person or nil, map = map > 0 and map or nil, x = (x + 0.5) / 4096, y = (y + 0.5) / 4096 }
end
LV.Peek = Peek

local function Decode(o, session, num, rec, t)
    local e = Peek(rec, session)
    -- a death to the wilds (3.8.7) is never a pin or a ground warning
    if not e or e.unknown or not e.map or (e.kind ~= "K" and e.kind ~= "D") then return { t = t, bad = true } end
    return { kind = e.kind, x = e.x, y = e.y, t = e.t, map = e.map, shared = e.shared, person = e.person, o = o,
        from = Short(o.name), full = o.name, id = o.key .. ":" .. session .. ":" .. num, norm = o.norm, log = true }
end

-- The victim's name and class, for the tooltip and the Ledger, read only
-- for pins that are drawn.
local function Victim(c, d)
    if d.vdone then return end
    d.vdone = true
    local pi = d.kind == "K" and d.person and d.o.pmap[d.person]
    local p = pi and ns.LogPack.ReadPerson(c.people[pi])
    if p and not p.unknown then d.vn, d.vc = p.name and Short(p.name), p.class end
end

-- Decoded events no window still asks for are dropped.
local function Prune()
    local cut
    for _, s in pairs(scans) do if not cut or s.cutoff < cut then cut = s.cutoff end end
    for key, mo in pairs(memo) do
        for session, ms in pairs(mo) do
            for num, d in pairs(ms) do if not cut or d.t < cut then ms[num] = nil end end
            if next(ms) == nil then mo[session] = nil end
        end
        if next(mo) == nil then memo[key] = nil end
    end
end

-- The circles pins and warnings read (3.8.7): the guild's (guild sharing
-- on), then your own for allies' events (sharing with allies on), and a
-- key that changes when either does.
local function Circles()
    local Log, out, sig = ns.Log, {}, {}
    if not Log then return out, "" end
    if Log.Active() and Log.Mem then out[#out + 1] = Log.Mem() end
    local AS = ns.AlliesSync
    if AS and ns.Allies and ns.Allies.On() and Log.InAllies then
        local ok, a = pcall(Log.InAllies, Log.Mem)
        if ok and a then out[#out + 1] = a end
    end
    for _, c in ipairs(out) do sig[#sig + 1] = c.id .. "#" .. c.changes end
    return out, table.concat(sig, "|")
end

-- Every visible guildmate's (and accepted ally's) events at or after
-- cutoff, by map, each event once whichever circle holds it (the guild's
-- first). Rebuilt only when a circle changes (or the cutoff moves back
-- past what's held).
local function Scan(name, cutoff)
    local Log = ns.Log
    local circles, sig = Circles()
    if #circles == 0 then return nil end
    local me = Norm((Log.Me()))
    local s = scans[name]
    if s and s.sig == sig and s.me == me and s.cutoff <= cutoff then return s end
    s = { sig = sig, me = me, cutoff = cutoff, byMap = {}, byId = {}, names = {} }
    local AS = ns.AlliesSync
    for _, c in ipairs(circles) do
    local ally = c.id:match("^allies:") ~= nil
    for _, o in ipairs(c.origins) do
        if not c.forgot[o.norm] and not (ally and (Log.Mine(o) or not (AS and AS.Shown(c, o)))) then
            s.names[o.norm] = true
            if o.norm ~= me then
                local mo = memo[o.key]
                if not mo then mo = {} memo[o.key] = mo end
                for session, times in pairs(o.times) do
                    local recs, ms = o.sess[session], mo[session]
                    for num, t in pairs(times) do
                        if t >= cutoff then
                            if not ms then ms = {} mo[session] = ms end
                            local d = ms[num]
                            if not d then d = Decode(o, session, num, recs[num], t) ms[num] = d end
                            if not d.bad and not d.shared and not s.byId[d.id] then
                                local list = s.byMap[d.map]
                                if not list then list = {} s.byMap[d.map] = list end
                                list[#list + 1] = d
                                s.byId[d.id] = d
                                d.ally = ally or nil
                                d.c = c
                            end
                        end
                    end
                end
            end
        end
    end
    end
    for other, os in pairs(scans) do
        if os.sig ~= sig then scans[other] = nil end
    end
    scans[name] = s
    Prune()
    return s
end
LV.Scan = Scan

-- A pin that came live, unnumbered (a guildmate on an older version, or a
-- kill from before their log began) is the same event as a log one when it's
-- theirs, the same kind, close in place and within 5 minutes (two PCs'
-- clocks). The live pin stays; the log's copy is left out.
local function SameAsLive(d, g)
    if g.kind ~= d.kind then return false end
    if Norm(g.full or g.from) ~= d.norm then return false end
    if math.abs((g.t or 0) - d.t) > 300 then return false end
    local dx, dy = (g.x or -1) - d.x, (g.y or -1) - d.y
    return dx * dx + dy * dy <= 0.0004 -- 0.02 of the map
end

function LV.Pins(mapID)
    local s = Scan("pins", time() - WINDOW)
    if not s then return {} end
    local z = ns.db and ns.db.maps and ns.db.maps[mapID]
    local gm = z and z.gmarks or {}
    local p = picks[mapID]
    if p and p.scan == s and p.n == #gm and p.last == gm[#gm] then return p.list end
    local list = {}
    local all = s.byMap[mapID]
    if all then
        local ids, plain = {}, {}
        for _, g in ipairs(gm) do
            if g.id then ids[g.id] = true else plain[#plain + 1] = g end
        end
        for _, d in ipairs(all) do
            if not ids[d.id] then
                local live = false
                for _, g in ipairs(plain) do if SameAsLive(d, g) then live = true break end end
                if not live then Victim(d.c, d) list[#list + 1] = d end
            end
        end
        table.sort(list, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.id < b.id end)
    end
    picks[mapID] = { scan = s, n = #gm, last = gm[#gm], list = list }
    return list
end

-- The maps to draw guild pins on: every map in `maps` (this character's
-- db.maps) and every map the log has pins for, sorted.
function LV.Maps(maps)
    local seen, out = {}, {}
    for mapID in pairs(maps or {}) do seen[mapID] = true out[#out + 1] = mapID end
    local s = Scan("pins", time() - WINDOW)
    for mapID in pairs(s and s.byMap or {}) do
        if not seen[mapID] then seen[mapID] = true out[#out + 1] = mapID end
    end
    table.sort(out)
    return out
end

function LV.Time(id)
    local s = scans.pins
    local d = s and id and s.byId[id]
    return d and d.t or nil
end

-- Guildmates' kills and deaths within radius cells of x, y since `since`
-- (default: the log's detail window). Returns a list of events ({ kind, x,
-- y, t, from, full, id, log }), kills, deaths. Each event once: a guild pin
-- whose id the log holds is the log's; a guildmate with a log counts from
-- it, not from their old unnumbered pins (as the guild pages do); pins from
-- a group member off the roster (g.ng) don't count.
function LV.Near(mapID, x, y, radius, since)
    since = since or (time() - ns.Log.WINDOW_DAYS * 86400)
    local s = Scan("near", floor(since / 3600) * 3600)
    local out, k, d = {}, 0, 0
    local r2 = radius * radius
    local function Add(e)
        local dx, dy = (e.x - x) * C.SW, (e.y - y) * C.SH
        if dx * dx + dy * dy <= r2 then
            out[#out + 1] = e
            if e.kind == "K" then k = k + 1 else d = d + 1 end
        end
    end
    if s then
        for _, e in ipairs(s.byMap[mapID] or {}) do if e.t >= since then Add(e) end end
    end
    local z = ns.db and ns.db.maps and ns.db.maps[mapID]
    if ns.cfg and ns.cfg.share and z and ns.Log.Active() then
        local forgot = ns.Log and ns.Log.Mem and ns.Log.Mem()
        forgot = forgot and forgot.forgot or {}
        for _, g in ipairs(z.gmarks or {}) do
            local norm = Norm(g.full or g.from)
            if (g.kind == "K" or g.kind == "D") and g.x and g.y and (g.t or 0) >= since
                and (not ns.FromGuild or ns.FromGuild(g)) and not forgot[norm]
                and not (g.id and s and s.byId[g.id]) and not (s and s.names[norm]) then
                Add(g)
            end
        end
    end
    return out, k, d
end

-- For tests: forget every cache.
function LV.Reset() memo, scans, picks = {}, {}, {} end

ns.LogView = LV
