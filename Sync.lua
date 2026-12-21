-- Warpath: Sync
-- Guild-wide battle haze (3.7). At login Warpath says hello over the guild's
-- addon channel; guildmates running 3.7 whisper back the parts of their own
-- battle haze (and dangerous ground) that changed since they last sent you
-- theirs, a little at a time behind kills, deaths and sightings. Each
-- guildmate's history is kept in its own layer, so nothing counts twice and
-- your own haze is never sent back to anyone as theirs.
--
-- Messages: "1|H|<full>|<version>"  hello; full = 1 asks for everything
--           again. The version (3.8.1) tells guildmates a newer Warpath is
--           out; older versions read only <full> and ignore the rest.
--           "1|B|<map>|<layer b|d>|<clear 0|1>|<cells>"  cells are
--           3 base-36 characters of cell index + 2 of strength (0.01 steps).
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Long, Print, Secret = ns.Long, ns.Print, ns.Secret

local db, gdb, cfg, myFull
ns.OnBind(function() db, gdb, cfg, myFull = ns.db, ns.gdb, ns.cfg, ns.myFull end)

local Sync = { stats = { sentMsgs = 0, gotMsgs = 0, gotFrom = {}, last = nil } }
local helloed = {}           -- sender -> true: we've asked them this session
local answering = {}         -- sender -> true: a reply is scheduled
local B36 = "0123456789abcdefghijklmnopqrstuvwxyz"
local PER_MSG = 44
local MAX_QUEUE = 400

local function Enc(n, width)
    local out = ""
    for _ = 1, width do
        local d = n % 36
        out = B36:sub(d + 1, d + 1) .. out
        n = math.floor(n / 36)
    end
    return out
end

local function Dec(str)
    local n = 0
    for i = 1, #str do
        local d = B36:find(str:sub(i, i), 1, true)
        if not d then return end
        n = n * 36 + d - 1
    end
    return n
end

-- Everything goes through the one send queue (Wire, Share.lua): hellos with
-- sightings, history behind them, taken in turn per guildmate.
local function Send(msg, target, prio, done)
    local Wire = ns.Wire
    return Wire.Send(msg, target and "WHISPER" or "GUILD", target, prio or Wire.NORMAL, function(ok, why)
        if ok then Sync.stats.sentMsgs = Sync.stats.sentMsgs + 1 end
        if done then done(ok, why) end
    end)
end

-- On GUILD, the hello also carries the war log's fields (Exchange.lua),
-- which older versions never read, and starts a catch-up request.
function Sync.Hello(full, to)
    if not cfg.share or S.inInstance then return end
    if not to and not IsInGuild() then return end
    local msg = ("%s|H|%s|%s"):format(C.PROTO, full and "1" or "0", ns.VERSION or "")
    local fields = not to and ns.Exchange and ns.Exchange.HelloFields("")
    Send(msg .. (fields or ""), to)
    if fields then ns.Exchange.Began() end
end

local function HaveGuildLayers()
    for _, z in pairs(db.maps) do
        if z.guildBattle and next(z.guildBattle) then return true end
    end
    return false
end

-- At login, a little after everything else.
-- If the war log hasn't decided the guild yet, the hello waits for it
-- (up to 30 s more), so it carries the log's fields.
function Sync.Start()
    if not cfg.share or not IsInGuild() then return end
    local function Go(tries)
        if tries < 15 and ns.Exchange and ns.Exchange.Waiting() then
            C_Timer.After(2, function() Go(tries + 1) end)
            return
        end
        Sync.Hello(not HaveGuildLayers())
    end
    C_Timer.After(8 + math.random() * 8, function() Go(0) end)
end

-- Queue everything of yours that changed since you last sent to this guildmate.
-- db.syncSent[to] moves only as far as what was really sent (guild sync; until
-- 3.8.5 it was stamped when queued, so anything then refused, cut by the
-- queue's cap or lost to a logoff was never sent again). Pieces go oldest
-- first; after each one is sent the stamp is just below the oldest change
-- not yet sent, and once all are sent, when this answer began. A piece
-- dropped stops the stamp: the next hello sends from there again.
local function Answer(to, full)
    answering[to] = nil
    if not cfg.share or not cfg.shareHistory or S.inInstance then return end
    db.syncSent = db.syncSent or {}
    local since = (not full and db.syncSent[to]) or -1
    local now = time()
    local groups = {}
    for mapID, z in pairs(db.maps) do
        local town = z.town or {}
        for _, pair in ipairs({ { "b", z.battle }, { "d", z.deaths } }) do
            local cells = {}
            for c, e in pairs(pair[2] or {}) do
                local ts = e.ts or 0
                if not town[c] and ts > since then
                    local v = math.min(1295, math.floor(Long(e) * 100 + 0.5))
                    if v >= 5 then cells[#cells + 1] = { ts, Enc(c, 3) .. Enc(v, 2) } end
                end
            end
            if #cells > 0 then
                table.sort(cells, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
                groups[#groups + 1] = { map = mapID, layer = pair[1], cells = cells }
            end
        end
    end
    table.sort(groups, function(a, b)
        if a.cells[1][1] ~= b.cells[1][1] then return a.cells[1][1] < b.cells[1][1] end
        if a.map ~= b.map then return a.map < b.map end
        return a.layer < b.layer
    end)
    local msgs = {} -- { text, oldest change in it }
    for _, g in ipairs(groups) do
        for i = 1, #g.cells, PER_MSG do
            local chunk = {}
            for k = i, math.min(#g.cells, i + PER_MSG - 1) do chunk[#chunk + 1] = g.cells[k][2] end
            local clear = (full or since < 0) and i == 1 and "1" or "0"
            msgs[#msgs + 1] = { ("%s|B|%d|%s|%s|%s"):format(C.PROTO, g.map, g.layer, clear, table.concat(chunk)), g.cells[i][1] }
        end
    end
    -- after piece k is sent: everything older than the oldest change in the
    -- pieces after it has gone
    local after = {}
    for k = #msgs, 1, -1 do after[k] = math.min(msgs[k][2], after[k + 1] or math.huge) end
    local batch = { broken = false }
    for k = 1, math.min(#msgs, MAX_QUEUE - ns.Wire.Pending(to)) do
        Send(msgs[k][1], to, ns.Wire.BULK, function(ok)
            if not ok then batch.broken = true end
            if batch.broken then return end
            -- pieces left out (the queue's cap) count as not yet sent
            db.syncSent[to] = after[k + 1] and (after[k + 1] - 1) or now
        end)
    end
    if #msgs == 0 then db.syncSent[to] = now end
end

-- A guildmate runs a newer release (3.8.1): say so once a session, and
-- again only for an even newer one. Test builds ("3.8.2-test1") aren't
-- published, so they never count.
local newestTold
local function CheckVersion(text)
    local _, _, _, ver = strsplit("|", text)
    if type(ver) ~= "string" or #ver > 12 or not ver:match("^%d+%.%d+%.%d+$") then return end
    if not ns.VersionOlder(ns.VERSION, ver) then return end
    if newestTold and not ns.VersionOlder(newestTold, ver) then return end
    newestTold = ver
    Print(("Warpath %s is out (you have %s): a guildmate is running it. Update from the CurseForge app, as \"Warpath Forever\".")
        :format(ver, ns.VERSION or "?"))
end
Sync.NewestTold = function() return newestTold end -- for tests

local function OnHello(text, sender, channel)
    CheckVersion(text)
    local _, _, _, ver = strsplit("|", text)
    if ns.Mugs and ns.Mugs.Heard then pcall(ns.Mugs.Heard, sender, ver or "") end
    -- guild sync: the war log's fields; a reply to someone else's hello
    -- (on GUILD) is for the war log only
    local h = ns.Exchange and ns.Exchange.ParseHello(text)
    if h then
        ns.Exchange.OnHello(h, sender, channel)
        if h.re ~= "" then return end
    end
    local full = text:sub(5, 5) == "1"
    -- ask them for theirs too, once a session
    if channel ~= "WHISPER" and not helloed[sender] then
        helloed[sender] = true
        C_Timer.After(1 + math.random() * 4, function() Sync.Hello(not HaveGuildLayers(), sender) end)
    end
    helloed[sender] = true
    if answering[sender] or not cfg.shareHistory then return end
    answering[sender] = true
    C_Timer.After(3 + math.random() * 17, function() Answer(sender, full) end)
end

local function OnHistory(text, sender)
    local _, _, mapID, layer, clear, cells = strsplit("|", text)
    mapID = tonumber(mapID)
    if not mapID or not cells or (layer ~= "b" and layer ~= "d") or not C_Map.GetMapInfo(mapID) then return end
    local key = layer == "b" and "guildBattle" or "guildDeaths"
    local t = ns.GuildLayer(mapID, key, sender)
    if clear == "1" then for c in pairs(t) do t[c] = nil end end
    local play = ns.PlayNow()
    for i = 1, #cells - 4, 5 do
        local c, v = Dec(cells:sub(i, i + 2)), Dec(cells:sub(i + 3, i + 4))
        if c and v and c < C.SW * C.SH then t[c] = { l = v / 100, tl = play } end
    end
    Sync.stats.gotMsgs = Sync.stats.gotMsgs + 1
    Sync.stats.gotFrom[sender] = true
    Sync.stats.last = time()
    if ns.Ground then ns.Ground.Forget(mapID) end
    S.dirty = true
end

function Sync.OnMessage(text, sender, channel)
    if ns.IsMe(sender) then return end
    -- guild sync: a whisper only from someone on the roster (Receive checks
    -- first; this keeps the haze sync safe if it's ever called another way)
    if ns.Roster.Accept(channel, sender) ~= "ok" then ns.Roster.Dropped(sender) return end
    if text:sub(3, 3) == "H" then OnHello(text, sender, channel) else OnHistory(text, sender) end
end

-- The game said a whisper's target isn't online: drop what's queued for them.
function Sync.Unreachable(name)
    return ns.Wire.DropTarget(name, "went offline")
end

-- /warpath share sync: ask every guildmate for everything again.
function Sync.Request()
    if not cfg.share then Print("sharing is off. /warpath share on turns it on.") return end
    if not IsInGuild() then Print("you're not in a guild.") return end
    Sync.Hello(true)
    Print("asked guildmates running Warpath 3.7 for their battle history. It arrives over the next minute or two.")
end

function Sync.Status()
    local senders, cells = {}, 0
    for _, z in pairs(db.maps) do
        for who, layer in pairs(z.guildBattle or {}) do
            senders[who] = true
            for _ in pairs(layer) do cells = cells + 1 end
        end
    end
    local n = 0
    for _ in pairs(senders) do n = n + 1 end
    Print(("guild battle haze: %d guildmate%s, %d spots | this session %d history messages received, %d sent, %d waiting%s")
        :format(n, n == 1 and "" or "s", cells, Sync.stats.gotMsgs, Sync.stats.sentMsgs, select(3, ns.Wire.Counts()),
            cfg.shareHistory and "" or " | sharing your history is OFF"))
end

---------------------------------------------------------------------------
-- Phase 0 of the guild sync: three tests run in game before the war log is
-- built on guesses. Each saves what it found in WarpathGlobal.syncProbe (to
-- be read from the saved file after logout) and prints one line.
--   "1|P|b|<run>|<first>|<raw bytes first..first+15>"  bytetest piece
--   "1|P|r|<run>|<first>|<lockdown 0/1>|<hex of what arrived>"  its answer
--   "1|P|x|<n>"                     ratetest filler; nobody answers
--   "1|P|t|<run>"                   timetest question
--   "1|P|u|<run>|<server time>|<PC time>"  its answer ("" if no server time)
-- A guildmate's client answers whispers by itself, at most ANSWER_MAX a
-- minute to one asker and ANSWER_ALL in all, so the tests can't be used to
-- make anyone flood. Guild-channel pieces get no answer (your echo is it).
-- Older versions count these as malformed and ignore them.
---------------------------------------------------------------------------
local Probe = {}
local PIECE, ANSWER_MAX, ANSWER_ALL = 16, 20, 40
local RATE_BURST, RATE_EVERY, RATE_STEPS = 25, 0.2, 100 -- 25 at once, then 5 a second for 20 s
local answered, runs = {}, {}

local function Hex(s) return (s:gsub(".", function(c) return ("%02x"):format(c:byte()) end)) end
local function Unhex(h)
    if #h % 2 == 1 or h:find("[^0-9a-f]") then return nil end
    return (h:gsub("..", function(x) return string.char(tonumber(x, 16)) end))
end
local function Piece(first)
    local t = {}
    for b = first, math.min(255, first + PIECE - 1) do t[#t + 1] = string.char(b) end
    return table.concat(t)
end

local function NewRun(kind)
    gdb.syncProbe = type(gdb.syncProbe) == "table" and gdb.syncProbe or {}
    local t = { at = time(), version = ns.VERSION }
    gdb.syncProbe[kind] = t
    local run = tostring(math.floor(GetTime() * 10) % 1000000)
    runs[run] = { kind = kind, t = t, seen = {} }
    return t, run
end

local function MayAnswer(sender)
    local now = GetTime()
    local function Room(key, max)
        local a = answered[key]
        if not a or now - a.t >= 60 then a = { t = now, n = 0 } answered[key] = a end
        return a.n < max, a
    end
    local okOne, one = Room(ns.Roster.Key(sender), ANSWER_MAX)
    local okAll, all = Room("#all", ANSWER_ALL)
    if not (okOne and okAll) then return false end
    one.n, all.n = one.n + 1, all.n + 1
    return true
end

-- A guildmate named in a command: the roster's spelling, or nil and why not.
local function Mate(name)
    if not name or name == "" then return end
    local known = ns.Roster.Known(name)
    if known == false then return nil, name .. " isn't on your guild roster" end
    if ns.IsMe(name) then return nil, "name a guildmate, not yourself" end
    return ns.Roster.Find(name) or name
end

local function List(bad)
    table.sort(bad)
    local out = {}
    for i = 1, math.min(#bad, 12) do out[i] = tostring(bad[i]) end
    return table.concat(out, ", ") .. (#bad > 12 and (" and " .. (#bad - 12) .. " more") or "")
end

local function Leg(r, label)
    local parts = { ("%s %d of %d back"):format(label, r.back, r.pieces) }
    if r.back > 0 or r.intact > 0 then parts[1] = parts[1] .. (", %d of 255 bytes intact"):format(r.intact) end
    if #r.bad > 0 then parts[#parts + 1] = "changed: " .. List(r.bad) end
    if #r.lengths > 0 then parts[#parts + 1] = "arrived a different length: bytes " .. table.concat(r.lengths, ", ") end
    if r.refused > 0 then parts[#parts + 1] = ("%d refused by the game (%s)"):format(r.refused, r.why or "?") end
    return table.concat(parts, "; ")
end

local function ByteLine(t)
    local legs = { Leg(t.guild, "guild echo") }
    if t.whisper then
        legs[#legs + 1] = t.whisper.back == 0 and t.whisper.refused == 0
            and ("whisper to %s: no answer (they need this test build, with sharing on)"):format(t.to)
            or Leg(t.whisper, "whisper to " .. t.to)
        if t.whisper.lockdown then legs[#legs] = legs[#legs] .. " (their chat lockdown was on)" end
    end
    local lock = (t.lockdownAtStart or t.lockdownSeen) and "on" or "off"
    if t.lockdownAtStart == nil and not t.lockdownSeen then lock = "unknown" end
    return ("bytetest: %s. Chat lockdown %s; %d unreadable messages meanwhile."):format(
        table.concat(legs, " | "), lock, t.unreadable or 0)
end

local function Report(run)
    local r = runs[run]
    if not r or r.reported then return end
    r.reported = true
    local t = r.t
    t.unreadable = ns.DiagCount("unreadable") - (r.unreadable0 or 0)
    if r.kind == "bytes" then t.line = ByteLine(t) end
    Print(t.line)
end

local function Leg0(pieces) return { pieces = pieces, sent = 0, refused = 0, back = 0, intact = 0, bad = {}, lengths = {} } end

function Probe.ByteTest(name)
    if not IsInGuild() then Print("bytetest needs a guild (it uses the guild channel's echo).") return end
    local to, err = Mate(name)
    if err then Print("bytetest: " .. err .. ".") return end
    local t, run = NewRun("bytes")
    local pieces = math.ceil(255 / PIECE)
    t.to, t.lockdownAtStart, t.mode, t.guild = to, ns.Lockdown(), ns.Wire.MODE, Leg0(pieces)
    if to then t.whisper = Leg0(pieces) end
    runs[run].unreadable0 = ns.DiagCount("unreadable")
    local function Count(leg)
        return function(ok, why)
            if ok then leg.sent = leg.sent + 1 else leg.refused, leg.why = leg.refused + 1, why end
        end
    end
    for first = 1, 255, PIECE do
        local msg = ("%s|P|b|%s|%d|"):format(C.PROTO, run, first) .. Piece(first)
        ns.Wire.Send(msg, "GUILD", nil, ns.Wire.NORMAL, Count(t.guild))
        if to then ns.Wire.Send(msg, "WHISPER", to, ns.Wire.NORMAL, Count(t.whisper)) end
    end
    Print(("bytetest: sending every byte 1 to 255 over the guild channel%s, in %d pieces. The result prints in about a minute.")
        :format(to and (" and to " .. to) or "", to and pieces * 2 or pieces))
    C_Timer.After(60, function() Report(run) end)
end

local function Arrived(run, leg, first, raw, theirLock)
    local r = runs[run]
    first = tonumber(first)
    local t = r and r.kind == "bytes" and r.t
    local l = t and t[leg]
    if not l or not first or r.seen[leg .. first] then return end
    r.seen[leg .. first] = true
    l.back = l.back + 1
    if theirLock then l.lockdown = true end
    if leg == "guild" and ns.Lockdown() then t.lockdownSeen = true end
    local want = Piece(first)
    if #raw == #want then
        for i = 1, #want do
            if raw:byte(i) == want:byte(i) then l.intact = l.intact + 1 else l.bad[#l.bad + 1] = first + i - 1 end
        end
    else
        l.lengths[#l.lengths + 1] = ("%d-%d"):format(first, first + #want - 1)
    end
    if l.back == l.pieces and (leg == "whisper" or not t.whisper or t.whisper.back == t.whisper.pieces) then
        Report(run)
    end
end

---------------------------------------------------------------------------
-- ratetest: around the queue on purpose (it measures the client's limit).
---------------------------------------------------------------------------
function Probe.RateTest()
    if Probe.rating then Print("ratetest is already running.") return end
    if not IsInGuild() then Print("ratetest needs a guild (it uses the guild channel).") return end
    if S.inInstance then Print("ratetest: not inside an instance.") return end
    local t, run = NewRun("rate")
    t.burst, t.burstOk, t.steady, t.steadyOk, t.codes, t.echoed = RATE_BURST, 0, 0, 0, {}, 0
    t.every, t.lockdown = RATE_EVERY, ns.Lockdown()
    Probe.rating = run
    ns.Wire.Hold(true)
    local n = 0
    local function Try(phase)
        n = n + 1
        local ok, res = pcall(C_ChatInfo.SendAddonMessage, C.COMM, ("%s|P|x|%d"):format(C.PROTO, n), "GUILD")
        if ok and (res == nil or res == true or res == 0) then
            t[phase .. "Ok"] = t[phase .. "Ok"] + 1
        else
            local code = ok and tostring(res) or "error"
            t.codes[code] = (t.codes[code] or 0) + 1
            if phase == "burst" and not t.firstRefused then t.firstRefused = n end
        end
    end
    for _ = 1, RATE_BURST do Try("burst") end
    local steps = 0
    C_Timer.NewTicker(RATE_EVERY, function()
        steps = steps + 1
        t.steady = t.steady + 1
        Try("steady")
        if steps < RATE_STEPS then return end
        ns.Wire.Spent()
        ns.Wire.Hold(false)
        C_Timer.After(5, function()
            Probe.rating = nil
            t.rate = t.steadyOk / (RATE_STEPS * RATE_EVERY)
            local codes = {}
            for code, k in pairs(t.codes) do codes[#codes + 1] = ("%s x%d"):format(code, k) end
            table.sort(codes)
            t.line = ("ratetest: burst %d of %d accepted%s; then %d of %d at %d a second, so %.1f a second held up%s; %d came back by echo%s.")
                :format(t.burstOk, t.burst, t.firstRefused and (" (refused from #" .. t.firstRefused .. ")") or "",
                    t.steadyOk, t.steady, math.floor(1 / RATE_EVERY + 0.5), t.rate,
                    t.steadyOk == t.steady and " (no limit reached)" or "", t.echoed,
                    #codes > 0 and ("; refusal codes " .. table.concat(codes, ", ")) or "")
            Print(t.line)
        end)
    end, RATE_STEPS)
    Print(("ratetest: %d guild messages at once, then %d a second for %d s. Don't play for half a minute; the result prints after.")
        :format(RATE_BURST, math.floor(1 / RATE_EVERY + 0.5), RATE_STEPS * RATE_EVERY))
end

---------------------------------------------------------------------------
-- timetest: does GetServerTime exist, and does a guildmate's agree?
---------------------------------------------------------------------------
local function ServerTime()
    if not GetServerTime then return nil end
    local ok, v = pcall(GetServerTime)
    if ok and type(v) == "number" and not Secret(v) then return v end
end

local function TimeLine(t)
    local own = t.hasServerTime and ("GetServerTime yes, server minus your PC clock %+d s"):format(t.serverMinusPC or 0)
        or "GetServerTime missing"
    if not t.to then return "timetest: " .. own .. "." end
    if not t.answered then
        return ("timetest: %s; %s: %s."):format(own, t.to,
            t.refused and ("not sent (" .. t.refused .. ")") or "no answer (they need this test build, with sharing on)")
    end
    if not t.theirServer then
        return ("timetest: %s; %s has no GetServerTime."):format(own, t.to)
    end
    return ("timetest: %s; %s's server time %+.0f s from yours (round trip %.1f s), their PC clock %+d s from server.")
        :format(own, t.to, t.theirMinusMine or 0, t.rtt or 0, t.theirServerMinusPC or 0)
end

function Probe.TimeTest(name)
    local to, err = Mate(name)
    if err then Print("timetest: " .. err .. ".") return end
    local t, run = NewRun("time")
    local st = ServerTime()
    t.hasServerTime, t.to = st ~= nil, to
    if st then t.serverMinusPC = st - time() end
    if not to then t.line = TimeLine(t) Print(t.line) return end
    t.askedAt = GetTime()
    ns.Wire.Send(("%s|P|t|%s"):format(C.PROTO, run), "WHISPER", to, ns.Wire.NORMAL, function(ok, why)
        if ok then t.sentAt = GetTime() else t.refused = why end
    end)
    Print(("timetest: asking %s for their server time."):format(to))
    C_Timer.After(20, function()
        if t.answered then return end
        t.line = TimeLine(t)
        Print(t.line)
    end)
end

local function TimeAnswer(run, theirs, pc)
    local r = runs[run]
    local t = r and r.kind == "time" and r.t
    if not t or t.answered then return end
    t.answered = true
    t.rtt = GetTime() - (t.sentAt or t.askedAt)
    local mine = ServerTime()
    t.theirServer = theirs
    if theirs and mine then t.theirMinusMine = theirs - (mine - t.rtt / 2) end
    if theirs and pc then t.theirServerMinusPC = theirs - pc end
    t.line = TimeLine(t)
    Print(t.line)
end

function Probe.OnMessage(text, sender, channel, isMe)
    local sub = text:sub(5, 5)
    local whisper = channel == "WHISPER" and not isMe
    if sub == "b" then
        local run, first, raw = text:match("^%d|P|b|(%d+)|(%d+)|(.*)$")
        if not run then return end
        if isMe and channel == "GUILD" then
            Arrived(run, "guild", first, raw)
        elseif whisper and MayAnswer(sender) then
            ns.Wire.Send(("%s|P|r|%s|%s|%s|%s"):format(C.PROTO, run, first, ns.Lockdown() and "1" or "0", Hex(raw:sub(1, 100))),
                "WHISPER", sender, ns.Wire.NORMAL)
        end
    elseif sub == "r" and whisper then
        local run, first, lock, hex = text:match("^%d|P|r|(%d+)|(%d+)|([01])|([0-9a-f]*)$")
        local raw = hex and Unhex(hex)
        if raw then Arrived(run, "whisper", first, raw, lock == "1") end
    elseif sub == "t" and whisper then
        local run = text:match("^%d|P|t|(%d+)$")
        if run and MayAnswer(sender) then
            local st = ServerTime()
            ns.Wire.Send(("%s|P|u|%s|%s|%d"):format(C.PROTO, run, st and tostring(st) or "", time()), "WHISPER", sender, ns.Wire.NORMAL)
        end
    elseif sub == "u" and whisper then
        local run, st, pc = text:match("^%d|P|u|(%d+)|(%d*)|(%d+)$")
        if run then TimeAnswer(run, tonumber(st), tonumber(pc)) end
    elseif sub == "x" and isMe then
        local r = Probe.rating and runs[Probe.rating]
        if r then r.t.echoed = r.t.echoed + 1 end
    end
end

-- The last result of each test, as saved, for /warpath share status.
function Probe.Lines()
    local out, p = {}, type(gdb.syncProbe) == "table" and gdb.syncProbe or {}
    for _, kind in ipairs({ "bytes", "rate", "time" }) do
        local t = p[kind]
        if type(t) == "table" and t.line then out[#out + 1] = date("%d %b %H:%M", t.at or 0) .. " " .. t.line end
    end
    return out
end

ns.Probe = Probe

ns.Sync = Sync
