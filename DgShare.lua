-- Warpath: DgShare (3.9.0)
-- Dungeon records between players, for the Dungeons tab's Guild and Allies
-- views (Joe, 2026-12-16: "the same thing we do for the PvP sections").
-- What goes: the character you're on, as a summary: class, loot-roll
-- totals, and per dungeon its runs, time inside, fastest, mobs, deaths and
-- the bosses slain. Never a run's party, its drops, your companions or
-- the gear you kept: those stay in your own book.
--
-- How it travels (everything through ns.Wire, as bulk):
--   Guild (needs "Share with my guild", cfg.share): once a session after
--   login and after each dungeon run, on GUILD:
--       1|U|new|i|n|piece      new = 1 on the session's first, and after a run
--                              half an hour later: a few of the guildmates who
--                              hear it whisper theirs back
--       (a reply is the same message, whispered, new = 0)
--   Allies: in the allies' envelope, whispered on each greeting and after
--   each run to allies online:
--       1|W|proof|U|i|n|piece
-- Kept in WarpathGlobal.dgShared.guild / .allies [sender] = the record,
-- with when it came and (guild) which guild it came from.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local concat = table.concat

local DS = {
    REPLY_POOL = 6,             -- about this many guildmates online answer a new hello
    REPLY_MIN = 3, REPLY_MAX = 15,
    LOGIN_DELAY = 40,           -- the first send waits this long after login
    ASK_GAP = 30 * 60,          -- after a run, guildmates are asked for theirs again (played seconds)
    MAX = 7800,                 -- the longest record sent: every version refuses one over 8000
    KEEP = 300,                 -- records kept per circle (the oldest go)
    NAME_MAX = 40,
}
local stats = { sent = 0, got = 0, bad = 0, replies = 0 }
DS.stats = stats
ns.DgShare = DS

local db, gdb, cfg
ns.OnBind(function()
    db, gdb, cfg = ns.db, ns.gdb, ns.cfg
    for _, s in pairs(gdb and type(gdb.dgShared) == "table" and gdb.dgShared or {}) do
        for _, r in pairs(type(s) == "table" and s or {}) do
            if type(r) == "table" and ns.Deeds then ns.Deeds.RollMonths(r.rolls) end
        end
    end
end)

local function Wire() return ns.Wire end
local function Ex() return ns.Exchange end
local function Me() return ns.myFull or ns.myName end
local function Clean(s, max)
    s = tostring(s or ""):gsub("[|;:,\n\r]", "")
    return s:sub(1, max or 40)
end

---------------------------------------------------------------------------
-- The record as text and back
---------------------------------------------------------------------------

-- 1;class;need n,sum,won;greed n,sum,won;best roll,kind;cruel roll,beat,kind
-- then one field per dungeon: id:runs:secs:best:kills:deaths:first:last:boss=n,boss=n
function DS.Pack(r)
    if type(r) ~= "table" then return nil end
    local rl = r.rolls or {}
    local function Roll(b) b = b or {} return ("%d,%d,%d"):format(b.n or 0, b.sum or 0, b.won or 0) end
    local out = { "1", Clean(r.class, 12), Roll(rl.need), Roll(rl.greed),
        rl.best and ("%d,%s"):format(rl.best.roll or 0, Clean(rl.best.kind, 6)) or "",
        rl.cruel and ("%d,%d,%s"):format(rl.cruel.roll or 0, rl.cruel.beat or 0, Clean(rl.cruel.kind, 6)) or "" }
    local ids = {}
    for id in pairs(r.dg or {}) do if type(id) == "number" then ids[#ids + 1] = id end end
    table.sort(ids)
    local base, size = #out, 0
    for _, id in ipairs(ids) do
        local d = r.dg[id]
        local bl = {}
        for b, n in pairs(d.bosses or {}) do bl[#bl + 1] = Clean(b, 32):gsub("=", "") .. "=" .. math.floor(n) end
        table.sort(bl)
        out[#out + 1] = ("%d:%d:%d:%d:%d:%d:%d:%d:%s"):format(id, d.runs or 0, d.secs or 0, d.best or 0,
            d.kills or 0, d.deaths or 0, d.first or 0, d.last or 0, concat(bl, ","))
    end
    -- too long (every dungeon and a few raids): the ones run longest ago go
    -- without their boss names, rather than the whole record being refused
    for _, s in ipairs(out) do size = size + #s + 1 end
    local old = {}
    for i, id in ipairs(ids) do old[i] = { at = base + i, last = r.dg[id].last or 0 } end
    table.sort(old, function(a, b) if a.last ~= b.last then return a.last < b.last end return a.at < b.at end)
    for _, e in ipairs(old) do
        if size <= DS.MAX then break end
        local short = out[e.at]:match("^" .. ("%d+:"):rep(8))
        size, out[e.at] = size - #out[e.at] + #short, short
    end
    return concat(out, ";")
end

function DS.Unpack(s)
    if type(s) ~= "string" or #s > 8000 then return nil end
    local f = { strsplit(";", s) }
    if f[1] ~= "1" or #f < 6 then return nil end
    local function Roll(t)
        local n, sum, won = (t or ""):match("^(%d+),(%d+),(%d+)$")
        if not n then return nil end
        return { n = tonumber(n), sum = tonumber(sum), won = tonumber(won) }
    end
    local r = { class = f[2] ~= "" and f[2] or nil, rolls = { need = Roll(f[3]), greed = Roll(f[4]) }, dg = {} }
    if not (r.rolls.need and r.rolls.greed) then return nil end
    local br, bk = f[5]:match("^(%d+),(%a*)$")
    if br then r.rolls.best = { roll = tonumber(br), kind = bk ~= "" and bk or nil } end
    local cr, cb, ck = f[6]:match("^(%d+),(%d+),(%a*)$")
    if cr then r.rolls.cruel = { roll = tonumber(cr), beat = tonumber(cb), kind = ck ~= "" and ck or nil } end
    for i = 7, math.min(#f, 60) do
        local id, runs, secs, best, kills, deaths, first, last, bosses =
            f[i]:match("^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):(.*)$")
        if not id then return nil end
        local d = { runs = tonumber(runs), secs = tonumber(secs), best = tonumber(best) > 0 and tonumber(best) or nil,
            kills = tonumber(kills), deaths = tonumber(deaths), first = tonumber(first) > 0 and tonumber(first) or nil,
            last = tonumber(last) > 0 and tonumber(last) or nil, bosses = {} }
        for b, n in bosses:gmatch("([^,=]+)=(%d+)") do d.bosses[b] = tonumber(n) end
        r.dg[tonumber(id)] = d
    end
    return r
end

---------------------------------------------------------------------------
-- Keeping what came
---------------------------------------------------------------------------

local function Store(circle)
    if type(gdb.dgShared) ~= "table" then gdb.dgShared = {} end
    local s = gdb.dgShared[circle]
    if type(s) ~= "table" then s = {} gdb.dgShared[circle] = s end
    return s
end

local function File(circle, sender, raw)
    local r = DS.Unpack(raw)
    if not r then stats.bad = stats.bad + 1 return end
    if not next(r.dg) then return end -- a hello from someone with no runs yet
    r.got = time()
    if circle == "guild" then r.guild = GetGuildInfo and GetGuildInfo("player") or nil end
    local s = Store(circle)
    -- their rolls by month: what their totals gained since the last record,
    -- in the month of their latest run
    local was, last = s[sender], nil
    for _, d in pairs(r.dg) do if d.last and (not last or d.last > last) then last = d.last end end
    local old = type(was) == "table" and type(was.rolls) == "table" and was.rolls
    if old then
        ns.Deeds.RollMonths(old)
        r.rolls.months, r.rolls.counted = old.months, old.counted
    end
    ns.Deeds.RollMonths(r.rolls, last and last <= time() and date("%Y-%m", last) or nil)
    s[sender] = r
    -- at most KEEP: the longest unheard go first
    local n, oldest, ok = 0, nil, nil
    for k, v in pairs(s) do
        n = n + 1
        if not oldest or (v.got or 0) < oldest then oldest, ok = v.got or 0, k end
    end
    if n > DS.KEEP and ok then s[ok] = nil end
    stats.got = stats.got + 1
    local CH = ns.Chronicle
    if CH and CH.Shown() == "dungeons" then pcall(CH.Refresh) end
end

-- Who the Dungeons tab reads for Guild: this guild's only.
function DS.Records(circle)
    local s = gdb and type(gdb.dgShared) == "table" and gdb.dgShared[circle]
    if type(s) ~= "table" then return {} end
    if circle ~= "guild" then return s end
    local g = GetGuildInfo and GetGuildInfo("player")
    local out = {}
    for k, r in pairs(s) do if type(r) == "table" and (not r.guild or r.guild == g) then out[k] = r end end
    return out
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

-- hello: a record with no runs in it still goes out, or a player new to
-- dungeons never asks for anyone else's.
local function Mine(hello)
    local r = gdb and type(gdb.dgChars) == "table" and gdb.dgChars[Me()]
    if type(r) == "table" and ns.Deeds and ns.Deeds.View then r = ns.Deeds.View(r) end
    if type(r) ~= "table" or not next(r.dg or {}) then return hello and DS.Pack(type(r) == "table" and r or {}) or nil end
    return DS.Pack(r)
end

local function Guild(new, to)
    if not (cfg and cfg.share) or not IsInGuild() or S.inInstance then return end
    local raw = Mine(new)
    local list = raw and Ex() and Ex().Pieces(("%s|U|%d|"):format(C.PROTO, new and 1 or 0), raw)
    if not list then return end
    for _, m in ipairs(list) do Wire().Send(m, to and "WHISPER" or "GUILD", to, Wire().BULK, nil, "U") end
    stats.sent = stats.sent + 1
    return true
end

local toldAlly = {} -- name key -> true: sent this session
function DS.ToAlly(p, name, again)
    local A, AS = ns.Allies, ns.AlliesSync
    if not (A and AS and AS.Head) or S.inInstance then return end
    local k = ns.Roster.Key(name)
    if toldAlly[k] and not again then return end
    local raw = Mine()
    local list = raw and Ex().Pieces(AS.Head(p) .. "U|", raw)
    if not list then return end
    toldAlly[k] = true
    for _, m in ipairs(list) do A.Whisper(name, m, true, "AB") end
    stats.sent = stats.sent + 1
end

local asked, waiting
-- After login (once) and after each run: guild, then allies online.
function DS.Announce(after)
    if after then C_Timer.After(after, function() DS.Announce() end) return end
    if S.inInstance then
        -- logged in inside, or straight into the next run: once you're out
        if not waiting then
            waiting = true
            C_Timer.After(60, function() waiting = nil DS.Announce() end)
        end
        return
    end
    -- the first of the session asks for theirs; so does one after a run, for
    -- what they sent while you couldn't hear it
    local ask = not asked or GetTime() - asked >= DS.ASK_GAP
    if Guild(ask) and ask then asked = GetTime() end
    local A = ns.Allies
    if A and A.On and A.On() then
        for _, p in ipairs(A.List()) do
            if p.st == "ok" and p.key then
                for k, c in pairs(p.chars or {}) do
                    if type(c.n) == "string" and toldAlly[k] then DS.ToAlly(p, c.n, true) end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Receiving
---------------------------------------------------------------------------

local replied = {}
-- Guildmates online known to run Warpath (Mugs.lua keeps who said hello),
-- at least one. Counting everyone online left a guild with a few Warpath
-- players among many mostly unanswered.
local function Peers()
    local n = 0
    for k in pairs(gdb and type(gdb.mugPeers) == "table" and gdb.mugPeers or {}) do
        if ns.Roster.online[k] then n = n + 1 end
    end
    return math.max(n, 1)
end
DS.Peers = Peers
-- Share.lua hands every 1|U| here (guild roster checked, not your own).
function DS.OnMessage(text, sender, channel)
    if #sender > DS.NAME_MAX then stats.bad = stats.bad + 1 return end
    local new, i, n, piece = text:match("^%d|U|(%d)|(%d+)|(%d+)|(.*)$")
    if not new then stats.bad = stats.bad + 1 return end
    local raw = Ex() and Ex().Collect("U" .. sender, i, n, piece)
    if not raw then return end
    File("guild", sender, raw)
    -- a guildmate asks: a few of us answer with ours
    if new == "1" and channel == "GUILD" and not (replied[sender] and GetTime() - replied[sender] < DS.ASK_GAP - 60) then
        replied[sender] = GetTime()
        if math.random() * Peers() < DS.REPLY_POOL then
            stats.replies = stats.replies + 1
            C_Timer.After(DS.REPLY_MIN + math.random() * (DS.REPLY_MAX - DS.REPLY_MIN), function() Guild(false, sender) end)
        end
    end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function() DS.Announce(DS.LOGIN_DELAY) end)

-- AlliesSync hands the envelope's U here (proof and sender already checked).
function DS.FromAlly(rest, sender)
    local i, n, piece = rest:match("^(%d+)|(%d+)|(.*)$")
    local raw = i and Ex() and Ex().Collect("WU" .. sender, i, n, piece)
    if raw then File("allies", sender, raw) end
end
