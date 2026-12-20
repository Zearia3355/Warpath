-- Warpath: AlliesSync
-- What allies exchange once paired (3.9.0, docs/design/allies.md, "What is
-- sent", "How it travels"): each side's own events, both ways, by
-- whisper, never passed on. Your whole record goes (detail, folds, the
-- seed, deaths to the wilds), as ranges against what the ally says they
-- hold of yours; your other characters' only with "Include my other
-- characters". Live kills and deaths go to allies online who can't hear
-- them on the guild channel or in your group; several waiting for one
-- ally go as one message. Their events are filed in your own circle
-- (allies:<faction>) and nowhere else; the guild's circle never sees them
-- and nothing of the guild's is ever sent to an ally.
--
-- Messages, inside the envelope 1|W|proof| (Allies.lua checks the proof
-- and the sender before anything here runs):
--   V|i|n|piece      what I hold of your own events (Log.PackHave), after
--                    a greeting whose fingerprint differs: "send me the rest"
--   E|name|install|session|closed|people+records    events, as Exchange's E
--   F|name|install|i|n|piece                        a fold, as Exchange's F
--   Z|more           the end of a catch-up; more = 1: ask again
--   L|install|session|record|people|<the guild's K or D message>
--                    a live kill or death; record and people may be empty
--                    (too long for one message: pinned, filed at catch-up)
--   S|<the guild's S message>   an enemy sighting (3.9.0, Joe 2026-12-17):
--                    shown with guildmates' sightings, never saved or filed
--   M|r|... / M|n|...  a raised mug, or a first, rung or level of theirs that
--                    offers one (3.10, Mugs.lua checks and words it)
--
-- Allies' kills and deaths also build the battle haze (3.9.0, Joe
-- 2026-12-17): each one filed here, live or at catch-up, adds to
-- z.allyBattle[their name], faded by its age. It is never sent on (Sync.lua
-- sends only the guild's layers).
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Log, P = ns.Log, ns.LogPack
local concat = table.concat

local AS = {
    ASK_GAP = 60,    -- the same ally character asked at most this often
    ROUNDS = 6,      -- catch-up rounds per ally character per session
    MAX_MSGS = 60,   -- events and folds per catch-up round, each way
    TICK = 0.5,      -- live events waiting are looked at this often
}
local stats = { got = 0, dropped = 0, filed = 0, live = 0, batched = 0, served = 0, asks = 0, last = nil }
AS.stats = stats

local function A() return ns.Allies end
local function Ex() return ns.Exchange end
local function Wire() return ns.Wire end
local function Key(n) return ns.Roster.Key(n) end
local function On() return A() and A().On() and not S.inInstance end

---------------------------------------------------------------------------
-- Whose originators: yours to send, theirs to file
---------------------------------------------------------------------------

-- Yours that go to allies: this install's (and your characters' seeds),
-- the character you're on only unless "Include my other characters".
local function MineToSend(o)
    if not Log.Mine(o) then return false end
    if ns.cfg and ns.cfg.allyAlts == false then return o.norm == Key(Log.MyName()) end
    return true
end
AS.MineToSend = MineToSend

-- An originator of ally p's: one of their installs, or a seed under a name
-- of theirs (a proven character, or a name their installs have sent).
local function Theirs(p, name, install, c)
    if type(install) ~= "string" or type(name) ~= "string" then return false end
    local inst = type(p.inst) == "table" and p.inst or {}
    -- never under your name, one of your characters' or another ally's
    local root, key = Log.Root(), Key(name)
    if Log.IsMine(name) or (root and root.chars[key]) then return false end
    local q = A().Find(name)
    if q and q ~= p then return false end
    if install ~= "seed" and A().Taken(install, p) then return false end
    if inst[install] then return true end
    if install ~= "seed" then return false end
    local norm = Key(name)
    if p.chars[norm] then return true end
    for _, o in ipairs(c and c.origins or {}) do
        if o.norm == norm and inst[o.install] then return true end
    end
    return false
end

AS.Theirs = Theirs

local function TheirKeep(p)
    local c = Log.Mem()
    return function(o) return Theirs(p, o.name, o.install, c) end
end

-- Your own fingerprint for allies (a greeting's): what you'd send.
function AS.Fingerprint()
    local ok, fp = pcall(Log.InAllies, function() return Log.FingerprintOf(MineToSend) end)
    return ok and fp or "0"
end

---------------------------------------------------------------------------
-- Sending
---------------------------------------------------------------------------

local function Head(p) return ("%s|W|%s|"):format(C.PROTO, A().MyProof(p)) end
AS.Head = Head

local function Env(p, to)
    local head = Head(p)
    return {
        events = function(o, session, closed)
            return ("%sE|%s|%s|%d|%d|"):format(head, o.name, o.install, session, closed)
        end,
        fold = function(o) return ("%sF|%s|%s|"):format(head, o.name, o.install) end,
        send = function(msg) return A().Whisper(to, msg, true, "AB") end,
    }
end

local rounds, asked = {}, {} -- name key -> catch-up rounds this session; last ask

-- Ask an ally character for the rest of yours... no: tell them what you
-- hold of theirs, so they send what you lack.
local function Ask(p, name)
    local k = Key(name)
    if (rounds[k] or 0) >= AS.ROUNDS or (asked[k] and GetTime() - asked[k] < AS.ASK_GAP) then return end
    local ok, raw = pcall(Log.InAllies, function() return Log.PackHave(Log.HaveOf(TheirKeep(p))) end)
    if not ok or not raw then return end
    local list = Ex().Pieces(Head(p) .. "V|", raw)
    if not list then return end
    asked[k], rounds[k] = GetTime(), (rounds[k] or 0) + 1
    stats.asks = stats.asks + 1
    for _, m in ipairs(list) do A().Whisper(name, m, true, "AB") end
end

function AS.OnGreeting(p, sender, fp)
    if not On() then return end
    local ok, held = pcall(Log.InAllies, function() return Log.FingerprintOf(TheirKeep(p)) end)
    if ok and held and held ~= fp then Ask(p, sender) end
    -- 3.9.0: your dungeon record, once a session (DgShare.lua)
    if ns.DgShare then pcall(ns.DgShare.ToAlly, p, sender) end
end

-- Their Have of yours: send what they lack of your own, newest first.
local function Serve(p, sender, raw)
    local their = Log.UnpackHave(raw)
    if not their then stats.dropped = stats.dropped + 1 return end
    local used, more = 0, false
    local ok, err = pcall(Log.InAllies, function()
        local c = Log.Mem()
        local mine = {}
        for _, o in ipairs(c.origins) do if MineToSend(o) then mine[o.key] = true end end
        local only = {}
        for key, t in pairs(their) do if mine[key] then only[key] = t end end -- what they hold of yours, nothing else
        local give, _, folds = Log.Missing(only)
        local list = {}
        for _, key in ipairs(folds) do list[#list + 1] = { key = key, fold = true } end
        for _, gv in ipairs(give) do if mine[gv.key] then list[#list + 1] = gv end end
        used, more = Ex().Serve(sender, list, AS.MAX_MSGS, Env(p, sender))
    end)
    if not ok then stats.dropped = stats.dropped + 1 return end
    stats.served = stats.served + 1
    A().Whisper(sender, Head(p) .. "Z|" .. (more and "1" or "0"), true, "AB")
end

---------------------------------------------------------------------------
-- Live
---------------------------------------------------------------------------

local waiting = {} -- ally character's name -> { p, list = { { msg, session, num } } }

local function Hears(name)
    -- the guild channel (a guildmate online, with sharing on) or your group;
    -- 3.9.0: the group hears only while guild sharing is on (Share.lua sends
    -- nothing anywhere with it off)
    if not (ns.cfg and ns.cfg.share) then return false end
    if ns.Roster and ns.Roster.Known(name) == true then return true end
    return A().InGroup(name)
end

local function Pending(name)
    local n = 0
    for _, item in ipairs(Wire().Items and Wire().Items(name) or {}) do if item.tag == "AL" then n = n + 1 end end
    return n
end

local function Flush(name, w)
    if #w.list == 0 or Pending(name) > 0 then return end
    local p = w.p
    local list = w.list
    w.list = {}
    if not (p.st == "ok" and p.key) then return end
    if #list == 1 then
        local e = list[1]
        local me, inst = Log.Me()
        local rec, ppl = "", ""
        pcall(Log.InAllies, function()
            local r, pp = Log.Events(Log.Key(me, inst), e.session, e.num, e.num)
            rec, ppl = r or "", pp or ""
        end)
        local head = Head(p) .. "L|"
        local msg = ("%s%s|%d|%s|%s|%s"):format(head, inst or "", e.session, rec, ppl, e.msg)
        if #msg > Wire().MAX_LEN then msg = ("%s%s|%d|||%s"):format(head, inst or "", e.session, e.msg) end
        if #msg <= Wire().MAX_LEN then A().Whisper(name, msg, false, "AL") stats.live = stats.live + 1 end
        return
    end
    -- several: one E message (or as few as fit), filed and pinned there from the log
    local lo, hi, session = math.huge, 0, list[1].session
    for _, e in ipairs(list) do
        if e.session == session then lo, hi = math.min(lo, e.num), math.max(hi, e.num) end
    end
    local me, inst = Log.Me()
    pcall(Log.InAllies, function()
        local env = Env(p, name)
        env.send = function(msg) return A().Whisper(name, msg, false, "AL") end
        Ex().SendEvents(name, Log.Key(me, inst), session, lo, hi, 10, env)
    end)
    stats.batched = stats.batched + #list
end

-- Your kill or death, just minted (Record.lua): msg is the guild's K or D
-- message without its log fields; session, num its identity.
function AS.Live(msg, session, num)
    if not On() or not (session and num) or type(msg) ~= "string" then return end
    if A().Lockdown() then return end
    for _, p in ipairs(A().List()) do
        if p.st == "ok" and p.key then
            for _, c in pairs(p.chars) do
                if type(c.n) == "string" and A().HeardAt(c.n) and A().Online(c.n) and not Hears(c.n) then
                    local w = waiting[c.n]
                    if not w then w = { p = p, list = {} } waiting[c.n] = w end
                    w.p = p
                    if #w.list < 40 then w.list[#w.list + 1] = { msg = msg, session = session, num = num } end
                    Flush(c.n, w)
                end
            end
        end
    end
end

-- A record just minted that has no live line (3.9.0: a battleground match
-- summary, BattleShare.lua): as one E message to every ally character
-- online, filed in their circle as a catch-up's would be. Returns how
-- many messages went.
function AS.LiveRecord(session, num)
    if not On() or not (session and num) then return 0 end
    if A().Lockdown() then return 0 end
    local me, inst = Log.Me()
    local sent = 0
    for _, p in ipairs(A().List()) do
        if p.st == "ok" and p.key then
            for _, c in pairs(p.chars) do
                if type(c.n) == "string" and A().HeardAt(c.n) and A().Online(c.n) then
                    pcall(Log.InAllies, function()
                        local env = Env(p, c.n)
                        env.send = function(msg) return A().Whisper(c.n, msg, false, "AL") end
                        sent = sent + (Ex().SendEvents(c.n, Log.Key(me, inst), session, num, num, 1, env) or 0)
                    end)
                end
            end
        end
    end
    stats.live = stats.live + sent
    return sent
end

-- Your enemy sighting (Record.lua), 3.9.0: to every ally character online
-- who can't hear it on the guild channel or in your group. As the guild's:
-- one per map cell a minute, and at most 10 waiting; dropped, not kept,
-- when the queue is full (a sighting is only news for 15 minutes).
local sightSent = {}
AS.SIGHT_WAIT = 10
function AS.LiveSight(mapID, x, y)
    if not On() or not (mapID and x and y) then return 0 end
    if A().Lockdown() then return 0 end
    local key = mapID .. ":" .. ns.Cell(x, y, C.SW, C.SH)
    local now = GetTime()
    if sightSent[key] and now - sightSent[key] < 60 then return 0 end
    sightSent[key] = now
    local msg = ("%s|S|%d|%.4f|%.4f"):format(C.PROTO, mapID, x, y)
    local sent = 0
    for _, p in ipairs(A().List()) do
        if p.st == "ok" and p.key then
            for _, c in pairs(p.chars) do
                if type(c.n) == "string" and A().HeardAt(c.n) and A().Online(c.n) and not Hears(c.n)
                        and Wire().Count("AS") < AS.SIGHT_WAIT then
                    if A().Whisper(c.n, Head(p) .. "S|" .. msg, false, "AS") then sent = sent + 1 end
                end
            end
        end
    end
    return sent
end

-- As Share.lua's Share builds the guild's message (Record.lua calls it
-- after its own Share): extra is the kill's or death's fields, without
-- the guild log's.
function AS.LiveShare(kind, mapID, x, y, extra, session, num)
    local msg = ("%s|%s|%d|%.4f|%.4f"):format(C.PROTO, kind, mapID, x, y)
    if extra and extra ~= "" then msg = msg .. "|" .. extra end
    local ok = pcall(AS.Live, msg:sub(1, 200), session, num)
    return ok
end

-- 3.10: a mug (Mugs.lua), body "M|r|..." or "M|n|...", to one ally character
-- online. Live, like a kill: it goes before catch-up and is exempt from the
-- in-instance send freeze (still respecting Lockdown()).
function AS.Mug(p, to, body)
    if not (A() and A().On()) or not (p and p.st == "ok" and p.key) or type(body) ~= "string" or #body > 160 then return false end
    if A().Lockdown() then return false end
    return A().Whisper(to, Head(p) .. body, false, "AM", true) and true or false
end

---------------------------------------------------------------------------
-- What comes in (already from an accepted ally, proven)
---------------------------------------------------------------------------

-- 3.9.0: an ally's kill or death, newly filed, into the haze (Warpath.lua's
-- AllyHeat), faded by its age as your own long memory fades
local function Haze(name, filed)
    if not (ns.AllyHeat and ns.LogView) then return end
    for _, f in ipairs(filed) do
        local e = ns.LogView.Peek(f.rec, f.session)
        if e and not e.unknown and e.map and e.x and e.y and (e.kind == "K" or e.kind == "D") then
            ns.AllyHeat(e.map, e.x, e.y, name, f.t, e.kind == "D")
        end
    end
end

local function File(p, sender, name, inst, s, recs, ppl)
    if not Theirs(p, name, inst, Log.InAllies(Log.Mem)) then stats.dropped = stats.dropped + 1 return nil end
    local filed = {}
    local ok, n = pcall(Log.InAllies, function()
        Log.onPut = function(session, rec, t) filed[#filed + 1] = { session = session, rec = rec, t = t } end
        local okF, res = pcall(Log.File, Log.Circle(), name, inst, s, recs, ppl, sender)
        Log.onPut = nil
        if not okF then error(res, 0) end
        return res
    end)
    Log.onPut = nil
    if ok and #filed > 0 then pcall(Haze, name, filed) end
    if ok and n then stats.filed = stats.filed + n stats.last = time() end
    if ok and n and n > 0 then A().Changed() end
    return ok and n or nil
end

local function OnLive(p, sender, rest)
    local inst, s, rec, ppl, msg = rest:match("^([^|]*)|(%d+)|([^|]*)|([^|]*)|(%d|[KD]|.*)$")
    if not inst or #msg > 255 then stats.dropped = stats.dropped + 1 return end
    local liveId
    s = tonumber(s)
    if rec ~= "" and Key(sender) ~= "" then
        local _, _, num = P.Head(rec, 1)
        if num and File(p, sender, sender, inst, s, rec, ppl) then
            liveId = ("%s:%d:%d"):format(Log.Key(sender, inst), s, num)
        end
    end
    if not (p.inst and p.inst[inst]) then stats.dropped = stats.dropped + 1 return end
    -- the line and the pin, as a guildmate's; hostile text can't carry a
    -- pipe (the fields are split on it) or run long
    for field in msg:gmatch("[^|]+") do if #field > 48 then stats.dropped = stats.dropped + 1 return end end
    if ns.LandAlly then ns.LandAlly(msg, sender, liveId) end
end

local partial = {}
function AS.OnMessage(text, sender, p)
    local kind, rest = text:match("^%d|W|%w+|(%u)|(.*)$")
    if kind == "M" then
        if not (A() and A().On()) then return end
        stats.got = stats.got + 1
        -- 3.10: a mug raised to you, or a note that offers one (Mugs.lua); allowed inside instances
        if #rest <= 160 and ns.Mugs then ns.Mugs.OnMessage("M|" .. rest, sender, "ALLY") else stats.dropped = stats.dropped + 1 end
        return
    end
    if not On() then return end
    if not kind then stats.dropped = stats.dropped + 1 return end
    stats.got = stats.got + 1
    local k = Key(sender)
    if kind == "E" then
        local name, inst, s, closed, body = rest:match("^([^|]*)|([^|]*)|(%d+)|(%d+)|(.*)$")
        local raw = body and Wire().Decode(body)
        local ppl, j
        if raw then ppl, j = P.RStr(raw, 1) end
        if not ppl then stats.dropped = stats.dropped + 1 return end
        s = tonumber(s)
        if File(p, sender, name, inst, s, raw:sub(j), ppl) and tonumber(closed) > 0 then
            pcall(Log.InAllies, Log.Close, Log.Key(name, inst), s, tonumber(closed))
        end
    elseif kind == "F" then
        local name, inst, i, n, piece = rest:match("^([^|]*)|([^|]*)|(%d+)|(%d+)|(.*)$")
        local raw = piece and Ex().Collect("WF" .. k .. Log.Key(name, inst), i, n, piece)
        if raw and Theirs(p, name, inst, Log.InAllies(Log.Mem)) then
            pcall(Log.InAllies, function() return Log.FileFold(Log.Circle(), name, inst, raw, sender) end)
            A().Changed()
        end
    elseif kind == "V" then
        local i, n, piece = rest:match("^(%d+)|(%d+)|(.*)$")
        local raw = i and Ex().Collect("WV" .. k, i, n, piece)
        if raw then Serve(p, sender, raw) end
    elseif kind == "Z" then
        stats.last = time()
        if rest == "1" then
            asked[k] = nil
            C_Timer.After(20, function() if On() then Ask(p, sender) end end)
        end
    elseif kind == "L" then
        OnLive(p, sender, rest)
    elseif kind == "S" then
        -- 3.9.0: an ally's sighting: exactly the guild's S message, nothing more
        if #rest <= 40 and rest:match("^%d|S|%d+|[%d.]+|[%d.]+$") and ns.LandAlly then
            ns.LandAlly(rest, sender)
        else
            stats.dropped = stats.dropped + 1
        end
    elseif kind == "U" then
        if ns.DgShare then ns.DgShare.FromAlly(rest, sender) end
    else
        stats.dropped = stats.dropped + 1
    end
end

-- A removed ally: nothing more goes to any of their characters.
function AS.Forget(p)
    for _, c in pairs(p.chars or {}) do
        if type(c.n) == "string" then
            waiting[c.n] = nil
            if Wire().DropAlly then Wire().DropAlly(c.n, "removed") end
            if ns.DropAllyHeat then ns.DropAllyHeat(c.n) end -- 3.9.0: their part of the haze
        end
    end
end

-- The pages and the map leave out what isn't an accepted ally's in your
-- own circle (a removed ally's events stay saved, unshown), and an ally
-- hidden from your pages from the pages. c: a circle in memory.
function AS.Shown(c, o, pages)
    if not (c and type(c.id) == "string" and c.id:match("^allies:")) then return true end
    if Log.Mine(o) then return true end
    for _, p in ipairs(A().List()) do
        if p.st == "ok" and Theirs(p, o.name, o.install, c) then return not (pages and p.hide) end
    end
    return false
end

C_Timer.NewTicker(AS.TICK, function()
    for name, w in pairs(waiting) do
        if #w.list > 0 then pcall(Flush, name, w) else waiting[name] = nil end
    end
end)

function AS.Reset()
    rounds, asked, waiting, partial, sightSent = {}, {}, {}, {}, {}
    for key, v in pairs(stats) do stats[key] = type(v) == "number" and 0 or nil end
end

ns.AlliesSync = AS
