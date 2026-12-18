-- Warpath: BattleShare
-- Battleground matches shared with the guild and your allies (3.9.0, the
-- BGs tab's Guild, Allies and All views). One summary a finished match:
-- the battleground, when, how long, the result and side, both scores,
-- your killing blows, honour kills, deaths, damage, healing, honour, bases
-- assaulted and defended, the bases your side held, the laurels earned,
-- your class and a few of the enemies you met most often (for the
-- circle's old acquaintances). Nothing else of the match goes: not your
-- team's names, not grudges, not the replay's timeline.
--
-- How it travels: as a record of the war log (LogPack version 3,
-- Log.Mint("B")), so it rides the channels the log already has and no new
-- message kind: the guild's circle (the hello, "send me your own events",
-- the relay) when guild sharing is on, and your own circle (allies by
-- whisper, never passed on) when sharing with allies is on. A record
-- stays within one message (LogPack.MATCH_MAX); the log's caps (500 a day
-- per player, the days ahead check) and its strict decoding apply to it
-- as to every event, and a 3.8.6 guildmate keeps and relays it unread.
-- After a match: the record whispered to allies online; the guild hears
-- of it through the one exit hello, which waits for the match's end when
-- you leave a battleground (Battle.lua, Events.lua), so it carries it.
--
-- What comes in is copied out of the log into WarpathGlobal.bgShared
-- (BS.Harvest, when the tab opens), because the log keeps detail 30 days
-- and folds only kills and deaths: [player key] = { n (Name-Realm), c
-- (class), circ = { [circle id] = true }, matches = { the last
-- BS.KEEP a battleground, as Battle.lua's, shared = true } }. A player
-- whose originators a circle no longer holds (an ally forgotten, a log
-- cleared) leaves that circle here too; the guild's view keeps only the
-- roster's members.
local ADDON, ns = ...
local Battle = ns.Battle

local BS = {
    KEEP = 50,        -- a member's matches kept per battleground, as your own (Battle.KEEP)
    MEMBERS = 150,    -- members kept; the longest unheard go first
    OUT = 8,          -- summaries waiting to leave an instance
    QKEEP = 200,      -- a member's queue waits kept (3.11), as your own (Queue.KEEP)
    QOUT = 20,        -- queue waits waiting to leave an instance
}
ns.BattleShare = BS
local stats = { queued = 0, minted = 0, allies = 0, taken = 0, dropped = 0 }
BS.stats = stats

local gdb
ns.OnBind(function() gdb = ns.gdb end)

local function Log() return ns.Log end
local function Norm(s) return (tostring(s or ""):gsub("[%s%-]", ""):lower()) end
local function Realm(name) return type(name) == "string" and name:match("%-(.+)$") or nil end
BS.Norm = Norm

---------------------------------------------------------------------------
-- Out: your finished match
---------------------------------------------------------------------------

-- The few enemies a summary names: of this match's, the ones you've met
-- most (your regulars, so the circle's acquaintances add up), realm left
-- off when it's yours.
local function Foes(rows)
    local F = gdb and type(gdb.bgFoes) == "table" and gdb.bgFoes or {}
    local list = {}
    for _, r in ipairs(rows or {}) do
        if type(r.name) == "string" and r.name ~= "" then
            local e = F[Battle.Key(r.name)]
            list[#list + 1] = { r = r, met = e and e.met or 1, hk = r.hk or 0 }
        end
    end
    table.sort(list, function(a, b)
        if a.met ~= b.met then return a.met > b.met end
        if a.hk ~= b.hk then return a.hk > b.hk end
        return a.r.name < b.r.name
    end)
    local mine = Realm(Log() and Log().MyName and Log().MyName())
    local out = {}
    for i = 1, math.min(#list, ns.LogPack.MATCH_FOES) do
        local r = list[i].r
        local name = r.name
        if mine and Realm(name) == mine then name = name:gsub("%-.*$", "") end
        out[i] = { n = name, c = r.class, side = (r.faction == 0 and "Horde") or (r.faction == 1 and "Alliance") or nil }
    end
    return out
end

-- A kept match (Battle.lua) as the log's summary (LogPack.PackMatch's e).
function BS.Summary(m, foes)
    local held = {}
    for _, p in ipairs(Battle.PLACES[m.bg] or {}) do
        local P = m.place and m.place[p.key]
        if P and (P.held or 0) > 0 then held[#held + 1] = p.key end
    end
    local ok, _, cls = pcall(UnitClass or function() end, "player")
    return { t = m.at, bg = m.bg, res = m.res ~= "fought" and m.res or nil, side = m.side, top = m.top, len = m.len,
        score = m.score, kb = m.kb, hk = m.hk, d = m.d, dmg = m.dmg, heal = m.heal, honor = m.honor,
        a = m.cols and m.cols[Battle.ASSAULTED], df = m.cols and m.cols[Battle.DEFENDED], held = held,
        laurels = m.laurels, cls = ok and type(cls) == "string" and cls or nil, foes = Foes(foes) }
end

-- Everything waiting, minted into the log once out of an instance.
function BS.Flush()
    if ns.S and ns.S.inInstance then return 0 end
    -- queue waits (3.11): into the log, never whispered live (they're small news)
    local qout = gdb and gdb.bgQOut
    if type(qout) == "table" and #qout > 0 then
        gdb.bgQOut = nil
        for _, f in ipairs(qout) do if Log().Mint("Q", f) then stats.minted = stats.minted + 1 end end
    end
    local out = gdb and gdb.bgOut
    if type(out) ~= "table" or #out == 0 then return 0 end
    local L, n = Log(), 0
    gdb.bgOut = nil
    for _, f in ipairs(out) do
        local session, num = L.Mint("B", f)
        if session then
            n = n + 1
            stats.minted = stats.minted + 1
            if ns.AlliesSync and ns.AlliesSync.LiveRecord then
                local ok, sent = pcall(ns.AlliesSync.LiveRecord, session, num)
                if ok and sent then stats.allies = stats.allies + sent end
            end
        end
    end
    return n
end

-- After Battle.Finish: the match's summary waits for the way out, then goes.
-- Nothing is kept or sent with both sharing switches off.
function BS.Queue(m, foes)
    if not (gdb and m and m.bg and m.at) then return end
    if not (Log() and Log().On and Log().On()) then return end
    gdb.bgOut = type(gdb.bgOut) == "table" and gdb.bgOut or {}
    local out = gdb.bgOut
    out[#out + 1] = BS.Summary(m, foes)
    while #out > BS.OUT do table.remove(out, 1) end
    stats.queued = stats.queued + 1
    return BS.Flush()
end

-- A queue's wait (3.11, Queue.lua): it waits for the way out like a
-- summary (the call usually takes you into the battleground), then goes
-- into the log. Nothing is kept or sent with both sharing switches off.
function BS.QueueWait(q)
    if not (gdb and q and q.bg and q.at and q.w) then return end
    if not (Log() and Log().On and Log().On()) then return end
    gdb.bgQOut = type(gdb.bgQOut) == "table" and gdb.bgQOut or {}
    local out = gdb.bgQOut
    out[#out + 1] = { t = q.at, bg = q.bg, w = q.w, est = q.est, out = q.out, g = q.g }
    while #out > BS.QOUT do table.remove(out, 1) end
    stats.queued = stats.queued + 1
    return BS.Flush()
end

---------------------------------------------------------------------------
-- In: the circles' summaries, kept
---------------------------------------------------------------------------

local function Store()
    if not gdb then return {} end
    gdb.bgShared = type(gdb.bgShared) == "table" and gdb.bgShared or {}
    return gdb.bgShared
end

-- A decoded summary as a kept match (Battle.lua's shape).
local function AsMatch(e, realm)
    local m = { bg = e.bg, at = e.t, len = e.len, res = e.res, side = e.side, score = e.score, top = e.top,
        kb = e.kb, hk = e.hk, d = e.d, dmg = e.dmg, heal = e.heal, honor = e.honor, shared = true }
    if e.a or e.df then m.cols = { [Battle.ASSAULTED] = e.a or 0, [Battle.DEFENDED] = e.df or 0 } end
    if Battle.PLACES[e.bg] then
        m.place = {}
        for _, k in ipairs(e.held or {}) do m.place[k] = { t = 0, h = 0, s = 0, f = 0, secs = 0, held = 1 } end
    end
    if e.laurels and #e.laurels > 0 then m.laurels = e.laurels end
    if e.foes and #e.foes > 0 then
        m.foes = {}
        for i, f in ipairs(e.foes) do
            m.foes[i] = { n = (realm and not f.n:find("-", 1, true)) and (f.n .. "-" .. realm) or f.n, c = f.c, side = f.side }
        end
    end
    return m
end

local function Member(S, circle, o, e)
    local key = Norm(o.name)
    local p = S[key]
    if not p then p = { n = o.name, matches = {}, circ = {} } S[key] = p end
    p.n, p.c = o.name, e.cls or o.cls or p.c
    p.circ[circle] = true
    p.heard = math.max(p.heard or 0, e.t or 0)
    return p
end

-- A shared queue wait (3.11) as Queue.lua keeps one, newest BS.QKEEP.
local function TakeWait(S, circle, o, e)
    local p = Member(S, circle, o, e)
    p.queue = type(p.queue) == "table" and p.queue or {}
    for _, q in ipairs(p.queue) do if q.at == e.t and q.bg == e.bg then return end end
    p.queue[#p.queue + 1] = { bg = e.bg, at = e.t, w = e.w, est = e.est, out = e.out, g = e.g }
    table.sort(p.queue, function(a, b) return a.at < b.at end)
    while #p.queue > BS.QKEEP do table.remove(p.queue, 1) end
    stats.taken = stats.taken + 1
end

local function Take(S, circle, o, e)
    if not (Battle.BY[e.bg] or e.bg:match("^%u+$")) then stats.dropped = stats.dropped + 1 return end
    local p = Member(S, circle, o, e)
    for _, m in ipairs(p.matches) do
        if m.at == e.t and m.bg == e.bg then return end
    end
    p.matches[#p.matches + 1] = AsMatch(e, Realm(o.name))
    table.sort(p.matches, function(a, b) return a.at < b.at end)
    local n = 0
    for i = #p.matches, 1, -1 do
        if p.matches[i].bg == e.bg then
            n = n + 1
            if n > BS.KEEP then table.remove(p.matches, i) end
        end
    end
    stats.taken = stats.taken + 1
end

local seen = {}   -- circle id .. originator key -> its changes, harvested
function BS.Harvest()
    local L, LC = Log(), ns.LedgerCircle
    if not (L and L.Circles and LC and LC.Decoded and gdb) then return end
    local S = Store()
    local held = {}
    for _, view in ipairs({ "guild", "allies" }) do
        for _, c in ipairs(L.Circles(view)) do
            held[c.id] = {}
            for _, o in ipairs(c.origins) do
                if not L.Mine(o) and not (c.forgot and c.forgot[o.norm]) then
                    held[c.id][Norm(o.name)] = true
                    local k = c.id .. "\1" .. o.key
                    if seen[k] ~= o.changes then
                        seen[k] = o.changes
                        for _, e in ipairs(LC.Decoded(c, o)) do
                            if e.kind == "B" then Take(S, c.id, o, e) elseif e.kind == "Q" then TakeWait(S, c.id, o, e) end
                        end
                    end
                end
            end
        end
    end
    -- a player no circle holds any more leaves it here too
    for key, p in pairs(S) do
        for id in pairs(p.circ or {}) do
            if held[id] and not held[id][key] then p.circ[id] = nil end
        end
        if not next(p.circ or {}) then S[key] = nil end
    end
    local list = {}
    for key, p in pairs(S) do list[#list + 1] = { key = key, at = p.heard or 0 } end
    if #list > BS.MEMBERS then
        table.sort(list, function(a, b) return a.at < b.at end)
        for i = 1, #list - BS.MEMBERS do S[list[i].key] = nil end
    end
end

-- The members of a view ("guild", "allies", "all") who shared a match or
-- a queue's wait (3.11): { { n, c, matches, queue }, ... }, by name. The guild's: the roster's members.
function BS.Members(view)
    local L = Log()
    local ids = {}
    for _, v in ipairs({ "guild", "allies" }) do
        if view == v or view == "all" then
            for _, c in ipairs(L and L.Circles and L.Circles(v) or {}) do ids[c.id] = v end
        end
    end
    local out = {}
    for _, p in pairs(gdb and type(gdb.bgShared) == "table" and gdb.bgShared or {}) do
        local ok = false
        for id in pairs(p.circ or {}) do
            local v = ids[id]
            if v == "allies" then ok = true
            elseif v == "guild" then
                local R = ns.Roster
                if not (R and R.Known) or R.Known(p.n) ~= false then ok = true end
            end
        end
        if ok and (#p.matches > 0 or (type(p.queue) == "table" and #p.queue > 0)) then out[#out + 1] = p end
    end
    table.sort(out, function(a, b) return a.n < b.n end)
    return out
end

-- Whether a view can be shown at all: its circle open (sharing on, a guild).
function BS.Open(view)
    local L = Log()
    return L and L.Circles and #L.Circles(view) > 0 or false
end

function BS.Reset()
    seen = {}
    for k in pairs(stats) do stats[k] = 0 end
end
