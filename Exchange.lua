-- Warpath: Exchange
-- The guild war log between players (docs/design/guild-sync-plan.md, Sync):
-- the hello's log fields and the few quiet replies to it, asking a player
-- for their own events, the relay (both ways, one guildmate, a budget),
-- lost sessions coming back, live kills and deaths filed by identity, and
-- the hello on leaving an instance. Log.lua stores; this file only talks.
-- Everything goes out through ns.Wire (Share.lua): live first, catch-up as
-- bulk. Every message names its circle (Tag); another circle's is dropped
-- and counted.
--
-- Messages (proto 1; the new kinds are whispered only to guildmates whose
-- hello carried log fields, so a 3.8.5 guildmate is never sent one):
--   K/D live, at the end:      |tag|install|session|record|people
--   H hello / reply, at the end: |tag|fp|install|session|num|online|held|cs|cl|re
--       fp: Log.Fingerprint; session, num: your own newest; online: seconds
--       online; held: identities held; cs, cl: your newest closed session
--       and its last number; re: "" for a hello, else the name key of the
--       player whose hello this answers (a reply, on GUILD)
--   Q  1|Q|tag|round|minDay|i|n|digest piece     relay request (whisper)
--   N  1|N|tag|round                             refusal: busy
--   A  1|A|tag|round|i|n|piece                   the relayer's Have for the
--                                                buckets that differ
--   G  1|G|tag|round|i|n|piece                   what the asker wants
--   E  1|E|tag|name|install|session|closed|people+records   events
--   F  1|F|tag|name|install|i|n|piece            one originator's fold
--   O  1|O|tag|ranges                            "send me your own events"
--   Z  1|Z|tag|round|more                        the relayer is done
-- Payloads are LogPack text (people names raw), through Wire.Encode.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Log, P = ns.Log, ns.LogPack
local U, floor, concat = P.U, math.floor, table.concat

local Ex = {
    REPLY_MIN = 1, REPLY_MAX = 8, -- a reply waits this long (random)
    REPLIES = 3,                  -- quiet once this many replies to a hello went by
    REPLY_POOL = 8,               -- about this many of the guildmates online wait to reply at all
    CHOOSE_AFTER = 10,            -- the asker picks a relayer this long after its hello
    ASK_MIN = 1, ASK_MAX = 5,     -- an own-events ask waits this long (random)
    MAX_MSGS = 60,                -- events and folds per request, each way
    HAVE_MSGS = 24,               -- Have pieces per request; older buckets wait
    ROUNDS = 3,                   -- requests per hello while more is left
    ROUND_GAP = 20,               -- between them
    WAIT_HAVE = 30,               -- no Have from the relayer in this long: the next one
    WAIT_DONE = 240,              -- no end from the relayer in this long: give up
    SERVE_MAX = 240,              -- a relayer is busy at most this long per asker
    EXIT_GAP = 60,                -- exit hellos at most this often
    ASK_AGAIN = 60,               -- the same player asked for own events at most this often
}
local stats = { sent = 0, got = 0, circle = 0, refused = 0, busy = 0, quiet = 0, replies = 0, asks = 0, served = 0,
    lost = 0, last = nil, relayer = nil, rounds = 0, bad = 0 }
Ex.stats = stats

local function Wire() return ns.Wire end
local function NameKey(n) return ns.Roster.Key(n) end
local function Active() return Log.Active() and not S.inInstance end
local function Rand(a, b) return a + math.random() * (b - a) end

-- The circle as a few characters (a hash of its id).
local tags = {}
local function TagOf(id)
    if not id then return nil end
    if not tags[id] then
        local h = 7
        for i = 1, #id do h = (h * 131 + id:byte(i)) % 1073741789 end
        tags[id] = U(h)
    end
    return tags[id]
end
local function MyTag() return TagOf(Log.Circle()) end
Ex.Tag = MyTag

local function MyKey()
    local name, install = Log.Me()
    return Log.Key(name, install)
end

local function Send(msg, to, prio, done)
    stats.sent = stats.sent + 1
    return Wire().Send(msg, to and "WHISPER" or "GUILD", to, prio or Wire().BULK, done, "L")
end

-- Pieces of at most 255 bytes: header .. "i|n|" .. encoded piece.
local function Pieces(head, payload)
    local list = Wire().Split(head .. "00|00|", payload)
    if not list or #list > 99 then return nil end
    local out = {}
    for i, m in ipairs(list) do
        out[i] = head .. ("%02d|%02d|"):format(i, #list) .. m:sub(#head + 7)
    end
    return out
end

-- Reassembly: key -> { n, got, parts }.
local partial = {}
local function Collect(key, i, n, piece)
    i, n = tonumber(i), tonumber(n)
    if not i or not n or i < 1 or i > n then return nil end
    for k, q in pairs(partial) do -- pieces that never all came: gone after 5 minutes
        if GetTime() - q.at > 300 then partial[k] = nil end
    end
    local p = partial[key]
    if not p or p.n ~= n then p = { n = n, got = 0, parts = {}, at = GetTime() } partial[key] = p end
    local raw = Wire().Decode(piece)
    if not raw then stats.bad = stats.bad + 1 return nil end
    if not p.parts[i] then p.got = p.got + 1 end
    p.parts[i] = raw
    if p.got < n then return nil end
    partial[key] = nil
    return concat(p.parts)
end

---------------------------------------------------------------------------
-- Live kills and deaths: the identity at the end of K and D
---------------------------------------------------------------------------

-- Your own event's fields for a K or D message ("" when it has none).
function Ex.LiveFields(session, num)
    if not (session and num and Log.Active()) then return "" end
    local name, install = Log.Me()
    local recs, ppl = Log.Events(Log.Key(name, install), session, num, num)
    if not recs or recs == "" then return "" end
    return ("|%s|%s|%d|%s|%s"):format(MyTag(), install, session, recs, ppl or "")
end

-- A K or D heard: file it when it came on GUILD from a roster member and
-- carries an identity. Returns the pin's id ("key:session:number") when
-- the log holds it, else nil. Old-format messages: nil, nothing done.
function Ex.FileLive(parts, kind, channel, sender)
    local at = kind == "K" and 16 or 10
    local tag, install, session, rec, ppl = parts[at], parts[at + 1], parts[at + 2], parts[at + 3], parts[at + 4]
    if not (tag and tag ~= "" and install and session and rec) then return nil end
    if not Log.Active() then return nil end
    if tag ~= MyTag() then stats.circle = stats.circle + 1 return nil end
    if channel ~= "GUILD" or ns.Roster.Known(sender) ~= true then return nil end
    session = tonumber(session)
    local _, _, num = P.Head(rec, 1)
    if not session or not num then return nil end
    local filed = Log.File(Log.Circle(), sender, install, session, rec, ppl, sender)
    if not filed then return nil end
    return ("%s:%d:%d"):format(Log.Key(sender, install), session, num)
end

---------------------------------------------------------------------------
-- Events and folds out
---------------------------------------------------------------------------

local function OriginOf(key)
    local c = Log.Mem()
    return c and c.byKey[key]
end

-- Queue one originator's events session..from..to to a player, at most
-- budget messages. Returns the messages queued. env (3.9.0, AlliesSync):
-- { events = fn(o, session, closed) -> the header, fold = fn(o) -> the
-- header, send = fn(msg, to) } in place of the guild's E and F and Send,
-- for the allies' envelope.
local function SendEvents(to, key, session, from, last, budget, env)
    local o = OriginOf(key)
    if not o or budget < 1 then return 0 end
    local recs, ppl = Log.Events(key, session, from, last)
    local list = recs and P.Split(recs)
    if not list or #list == 0 then return 0 end
    local people = P.SplitPeople(ppl or "") or {}
    local closed = Log.Closed(key, session) or 0
    local head = env and env.events(o, session, closed)
        or ("%s|E|%s|%s|%s|%d|%d|"):format(C.PROTO, MyTag(), o.name, o.install, session, closed)
    local send = env and env.send or Send
    local n, cur, curP = 0, {}, {}
    local function Build(rs, pp) return Wire().Encode(P.Str(P.PackPeople(pp)) .. concat(rs)) end
    local function Flush()
        if #cur == 0 then return end
        send(head .. Build(cur, curP), to)
        n, cur, curP = n + 1, {}, {}
    end
    for _, rec in ipairs(list) do
        if n >= budget then break end
        local e = P.Unpack(rec, session)
        local pn = e and e.person
        local tryP = {}
        for k, v in pairs(curP) do tryP[k] = v end
        if pn and people[pn] then tryP[pn] = people[pn] end
        local try = {}
        for i, r in ipairs(cur) do try[i] = r end
        try[#try + 1] = rec
        if #head + #Build(try, tryP) <= Wire().MAX_LEN then
            cur, curP = try, tryP
        else
            Flush()
            if n >= budget then break end
            local one = {}
            if pn and people[pn] then one[pn] = people[pn] end
            if #head + #Build({ rec }, one) <= Wire().MAX_LEN then cur, curP = { rec }, one end
        end
    end
    if n < budget then Flush() end
    return n
end

Ex.SendEvents = SendEvents

local function SendFold(to, key, env)
    local o = OriginOf(key)
    local raw = Log.Fold(key)
    if not o or not raw then return 0 end
    local list = Pieces(env and env.fold(o) or ("%s|F|%s|%s|%s|"):format(C.PROTO, MyTag(), o.name, o.install), raw)
    for _, m in ipairs(list or {}) do (env and env.send or Send)(m, to) end
    return list and #list or 0
end

-- Give: entries of Log.Missing's give (or wants served), newest first.
local function Serve(to, list, budget, env)
    local used = 0
    for _, g in ipairs(list) do
        if used >= budget then return used, true end
        if g.fold then used = used + SendFold(to, g.key, env)
        else used = used + SendEvents(to, g.key, g.session, g.from, g.to, budget - used, env) end
    end
    return used, used >= budget
end
Ex.Serve, Ex.Pieces, Ex.Collect = Serve, Pieces, Collect

---------------------------------------------------------------------------
-- The hello: fields, replies, own events, lost sessions
---------------------------------------------------------------------------

local heard = {}     -- helloer key -> replies to their hello gone by
local asked = {}     -- player key -> when we last asked them for their own events
local round          -- the asker's current request (below)

-- The fields a hello or reply ends with, or nil when the log isn't active.
function Ex.HelloFields(re)
    if not Log.Active() then return nil end
    local name, install, session, num = Log.Me()
    local cs, cl = Log.MyClosed()
    local fp = Log.Fingerprint()
    local held = P.RU(fp, 1) or 0
    local online = floor(GetTime() - (Log.state.loginAt or GetTime()))
    return ("|%s|%s|%s|%d|%d|%d|%d|%d|%d|%s"):format(MyTag(), fp, install, session, num, online, held, cs, cl, re or "")
end

-- Is the hello waiting for the guild to be decided (Sync.Start asks)?
function Ex.Waiting()
    return ns.cfg and ns.cfg.share and Log.Root() ~= nil and not Log.state.decided
end

-- A hello's log fields, or nil (a hello from 3.8.5 or older).
function Ex.ParseHello(text)
    local p = { strsplit("|", text) }
    if #p < 14 or p[5] == "" then return nil end
    local h = { tag = p[5], fp = p[6], install = p[7], session = tonumber(p[8]), num = tonumber(p[9]),
        online = tonumber(p[10]), held = tonumber(p[11]), cs = tonumber(p[12]), cl = tonumber(p[13]), re = p[14] }
    if not (h.session and h.num and h.online and h.held and h.cs and h.cl) or h.install == "" then return nil end
    return h
end

-- Ask a player for their own events we lack (session top numbers from
-- their hello or reply), after a moment, if still lacking then.
local function CheckOwn(sender, h)
    local okey, k = Log.Key(sender, h.install), NameKey(sender)
    if Log.Key(Log.Me()) == okey then return end
    local function Ranges()
        local out = {}
        for _, st in ipairs({ { h.session, h.num }, { h.cs, h.cl } }) do
            if st[1] > 0 and st[2] > 0 then
                local r = Log.Lacking(okey, st[1], st[2])
                for i = 1, #r, 2 do out[#out + 1] = U(st[1]) .. U(r[i]) .. U(r[i + 1]) end
            end
        end
        return out
    end
    if #Ranges() == 0 then return end
    if asked[k] and GetTime() - asked[k] < Ex.ASK_AGAIN then return end
    asked[k] = GetTime()
    C_Timer.After(Rand(Ex.ASK_MIN, Ex.ASK_MAX), function()
        if not Active() then return end
        local r = Ranges()
        if #r == 0 then return end
        stats.asks = stats.asks + 1
        local body = Wire().Encode(concat(r, "", 1, math.min(#r, 20)))
        Send(("%s|O|%s|%s"):format(C.PROTO, MyTag(), body), sender, Wire().NORMAL)
    end)
end

-- Sessions of theirs we hold that their hello says they lack: newer than
-- their newest closed one and older than the one they're in (a crash, a
-- restored backup). Sent by repliers only, so at most three send them.
local function PushLost(sender, h)
    local okey = Log.Key(sender, h.install)
    local budget = Ex.MAX_MSGS
    for _, s in ipairs(Log.Sessions(okey)) do
        if s < h.session and s > h.cs then
            local n = SendEvents(sender, okey, s, 1, nil, budget)
            if n > 0 then stats.lost = stats.lost + 1 end
            budget = budget - n
            if budget < 1 then break end
        end
    end
end

local function Reply(sender, k, h)
    if not Active() then return end
    if (heard[k] or 0) >= Ex.REPLIES then stats.quiet = stats.quiet + 1 return end
    local fields = Ex.HelloFields(k)
    if not fields then return end
    heard[k] = (heard[k] or 0) + 1 -- our own echo is never heard
    stats.replies = stats.replies + 1
    Wire().Send(("%s|H|0|%s"):format(C.PROTO, ns.VERSION or "") .. fields, "GUILD", nil, Wire().NORMAL, nil, "H")
    PushLost(sender, h)
end

-- A hello or reply with log fields, heard on GUILD.
function Ex.OnHello(h, sender, channel)
    if channel ~= "GUILD" or not Active() then return end
    if h.tag ~= MyTag() then stats.circle = stats.circle + 1 return end
    stats.got = stats.got + 1
    local k = NameKey(sender)
    -- their newest closed session, as they say it ended
    if h.cs > 0 and h.cl > 0 then Log.Close(Log.Key(sender, h.install), h.cs, h.cl) end
    if h.re == "" then
        heard[k] = 0
        -- in a large guild most stay quiet from the start, so a few replies
        -- sent in the same moment can't add up past REPLIES
        local online = 0
        for n, on in pairs(ns.Roster.online) do if on and n ~= k then online = online + 1 end end
        if math.random() * math.max(online, 1) < Ex.REPLY_POOL then
            C_Timer.After(Rand(Ex.REPLY_MIN, Ex.REPLY_MAX), function() Reply(sender, k, h) end)
        else
            stats.quiet = stats.quiet + 1
        end
    else
        heard[h.re] = (heard[h.re] or 0) + 1
        if h.re == NameKey(Log.Me()) and round and round.state == "hello" then
            round.replies[#round.replies + 1] = { name = sender, fp = h.fp, held = h.held, online = h.online }
        end
    end
    CheckOwn(sender, h)
end

---------------------------------------------------------------------------
-- The relay, asker's side: pick the replier holding most (then online
-- longest) whose fingerprint differs, send it our digest; on its Have,
-- send it what it lacks and ask for what we lack; on a refusal or no
-- answer, the next one.
---------------------------------------------------------------------------

local function MinDay() return P.DayOf(Log.Now()) - Log.WINDOW_DAYS + 1 end

local Choose -- below

local function Ask(r, who)
    r.state, r.relayer, r.id = "asked", who.name, tostring(math.random(100000, 999999))
    r.minDay = MinDay()
    local list = Pieces(("%s|Q|%s|%s|%d|"):format(C.PROTO, MyTag(), r.id, r.minDay), Log.PackDigest(Log.Digest(r.minDay)))
    for _, m in ipairs(list or {}) do Send(m, who.name, Wire().NORMAL) end
    local id = r.id
    C_Timer.After(Ex.WAIT_HAVE, function()
        if round == r and r.state == "asked" and r.id == id then Choose(r) end
    end)
end

function Choose(r)
    if round ~= r or not Active() then return end
    local mine = Log.Fingerprint()
    local list, same = {}, false
    for _, c in ipairs(r.replies) do
        if c.fp == mine then same = true
        elseif not r.tried[NameKey(c.name)] then list[#list + 1] = c end
    end
    table.sort(list, function(a, b)
        if a.held ~= b.held then return a.held > b.held end
        return a.online > b.online
    end)
    local who = list[1]
    if not who then
        r.state = "done"
        if same then stats.last = time() end
        return
    end
    r.tried[NameKey(who.name)] = true
    Ask(r, who)
end

-- Start a request after a hello went out (Sync.Hello calls this).
function Ex.Began()
    local r = { replies = {}, tried = {}, state = "hello", rounds = 0 }
    round = r
    C_Timer.After(Ex.CHOOSE_AFTER, function() if round == r and r.state == "hello" then r.state = "choose" Choose(r) end end)
end

local function OnHave(r, sender, payload)
    local i, set, blist = 1, {}, {}
    local nb
    nb, i = P.RU(payload, 1)
    if not nb then stats.bad = stats.bad + 1 return end
    for _ = 1, nb do
        local b
        b, i = P.RU(payload, i)
        if not b then stats.bad = stats.bad + 1 return end
        set[b], blist[#blist + 1] = true, b
    end
    local their = Log.UnpackHave(payload:sub(i))
    if not their then stats.bad = stats.bad + 1 return end
    local give, want, folds = Log.Missing(their, set, r.minDay)
    -- both ways: what it lacks goes to it, what we lack we ask for
    for _, key in ipairs(folds) do give[#give + 1] = { key = key, fold = true } end
    Serve(sender, give, Ex.MAX_MSGS)
    local out = { U(#want) }
    for _, w in ipairs(want) do
        out[#out + 1] = P.Str(w.n) .. P.Str(w.id) .. U(w.fold and 0 or w.session) .. U(w.from or 0) .. U(w.to or 0)
    end
    r.state = "getting"
    local list = Pieces(("%s|G|%s|%s|"):format(C.PROTO, MyTag(), r.id), concat(out))
    for _, m in ipairs(list or {}) do Send(m, sender, Wire().NORMAL) end
    local id = r.id
    C_Timer.After(Ex.WAIT_DONE, function() if round == r and r.id == id and r.state == "getting" then r.state = "done" end end)
end

local function OnDone(r, sender, more)
    r.state = "done"
    stats.last, stats.relayer, stats.rounds = time(), sender, stats.rounds + 1
    r.rounds = r.rounds + 1
    if more == "1" and r.rounds < Ex.ROUNDS then
        C_Timer.After(Ex.ROUND_GAP, function()
            if round ~= r or not Active() then return end
            Ask(r, { name = sender })
        end)
    end
end

---------------------------------------------------------------------------
-- The relay, relayer's side: one catch-up at a time.
---------------------------------------------------------------------------

local serving -- { key, name, round, at, minDay }

local function Busy(k)
    return serving and serving.key ~= k and GetTime() - serving.at < Ex.SERVE_MAX
end

local function OnRequest(sender, id, minDay, payload)
    local k = NameKey(sender)
    local theirs = Log.UnpackDigest(payload)
    minDay = tonumber(minDay)
    if not theirs or not minDay then stats.bad = stats.bad + 1 return end
    serving = { key = k, name = sender, round = id, at = GetTime(), minDay = minDay }
    stats.served = stats.served + 1
    local mine, seen, diff = {}, {}, {}
    for _, e in ipairs(Log.Digest(minDay)) do mine[e[1]] = e end
    for _, e in ipairs(theirs) do
        seen[e[1]] = true
        local m = mine[e[1]]
        if not m or m[2] ~= e[2] or m[3] ~= e[3] then diff[#diff + 1] = e[1] end
    end
    for b in pairs(mine) do if not seen[b] then diff[#diff + 1] = b end end
    table.sort(diff, function(x, y) if (x == 0) ~= (y == 0) then return y == 0 end return x > y end)
    -- newest buckets first; older ones wait for the next request
    local head = ("%s|A|%s|%s|"):format(C.PROTO, MyTag(), id)
    local list, more
    for n = #diff, 1, -1 do
        local set, bl = {}, { U(n) }
        for j = 1, n do set[diff[j]] = true bl[#bl + 1] = U(diff[j]) end
        list = Pieces(head, concat(bl) .. Log.PackHave(Log.Have(set, minDay)))
        if list and (#list <= Ex.HAVE_MSGS or n == 1) then break end
        more = true
    end
    if #diff == 0 then list = Pieces(head, U(0) .. Log.PackHave({})) end
    serving.more = more
    for _, m in ipairs(list or {}) do Send(m, sender) end
end

local function OnGet(sender, id, payload)
    if not serving or serving.key ~= NameKey(sender) or serving.round ~= id then return end
    local i, list = 1, {}
    local ok = pcall(function()
        local function N() local v v, i = P.RU(payload, i) if not v then error("cut") end return v end
        local function T() local v v, i = P.RStr(payload, i) if not v then error("cut") end return v end
        for _ = 1, N() do
            local name, inst, s, a, b = T(), T(), N(), N(), N()
            list[#list + 1] = { key = Log.Key(name, inst), fold = s == 0 or nil, session = s, from = a, to = b }
        end
    end)
    if not ok then stats.bad = stats.bad + 1 end
    local _, capped = Serve(sender, list, Ex.MAX_MSGS)
    local done = serving
    Send(("%s|Z|%s|%s|%s"):format(C.PROTO, MyTag(), id, (capped or done.more) and "1" or "0"), sender, Wire().BULK,
        function() if serving == done then serving = nil end end)
end

---------------------------------------------------------------------------
-- Whispers in
---------------------------------------------------------------------------

local KINDS = { Q = true, N = true, A = true, G = true, E = true, F = true, O = true, Z = true }
Ex.KINDS = KINDS

-- Share.lua's Receive hands every Q N A G E F O Z here.
function Ex.OnMessage(text, sender, channel)
    local kind = text:sub(3, 3)
    if channel ~= "WHISPER" then stats.bad = stats.bad + 1 return end
    if not Active() then return end
    local tag, rest = text:match("^%d|%a|([^|]*)|(.*)$")
    if not tag then stats.bad = stats.bad + 1 return end
    if tag ~= MyTag() then stats.circle = stats.circle + 1 return end
    stats.got = stats.got + 1
    local k = NameKey(sender)
    if kind == "E" then
        local name, inst, s, closed, body = rest:match("^([^|]*)|([^|]*)|(%d+)|(%d+)|(.*)$")
        local raw = body and Wire().Decode(body)
        local ppl, j
        if raw then ppl, j = P.RStr(raw, 1) end
        if not ppl then stats.bad = stats.bad + 1 return end
        s = tonumber(s)
        Log.File(Log.Circle(), name, inst, s, raw:sub(j), ppl, sender)
        if tonumber(closed) > 0 then Log.Close(Log.Key(name, inst), s, tonumber(closed)) end
    elseif kind == "F" then
        local name, inst, i, n, piece = rest:match("^([^|]*)|([^|]*)|(%d+)|(%d+)|(.*)$")
        local raw = piece and Collect("F" .. k .. Log.Key(name, inst), i, n, piece)
        if raw then Log.FileFold(Log.Circle(), name, inst, raw, sender) end
    elseif kind == "O" then
        local raw = Wire().Decode(rest)
        if not raw then stats.bad = stats.bad + 1 return end
        local i, budget, me = 1, Ex.MAX_MSGS, MyKey()
        while i <= #raw and budget > 0 do
            local s, a, b
            s, i = P.RU(raw, i) if not s then break end
            a, i = P.RU(raw, i) if not a then break end
            b, i = P.RU(raw, i) if not b then break end
            budget = budget - SendEvents(sender, me, s, a, b, budget)
        end
    elseif kind == "Q" then
        local id, minDay, i, n, piece = rest:match("^(%d+)|(%d+)|(%d+)|(%d+)|(.*)$")
        if not id then stats.bad = stats.bad + 1 return end
        if Busy(k) then
            stats.busy = stats.busy + 1
            if tonumber(i) == 1 then Send(("%s|N|%s|%s"):format(C.PROTO, MyTag(), id), sender, Wire().NORMAL) end
            return
        end
        local raw = Collect("Q" .. k .. id, i, n, piece)
        if raw then OnRequest(sender, id, minDay, raw) end
    elseif kind == "G" then
        local id, i, n, piece = rest:match("^(%d+)|(%d+)|(%d+)|(.*)$")
        local raw = id and Collect("G" .. k .. id, i, n, piece)
        if raw then OnGet(sender, id, raw) end
    else
        local r = round
        local id, tail = rest:match("^(%d+)|?(.*)$")
        if not (r and id and r.id == id and NameKey(r.relayer or "") == k) then return end
        if kind == "N" then
            if r.state == "asked" then stats.refused = stats.refused + 1 Choose(r) end
        elseif kind == "A" then
            local i, n, piece = tail:match("^(%d+)|(%d+)|(.*)$")
            local raw = i and Collect("A" .. k .. id, i, n, piece)
            if raw and r.state == "asked" then OnHave(r, sender, raw) end
        elseif kind == "Z" then
            OnDone(r, sender, tail)
        end
    end
end

---------------------------------------------------------------------------
-- Leaving an instance: the same hello, once.
---------------------------------------------------------------------------

local lastExit = -1000
function Ex.OnLeaveInstance()
    if not Log.Active() or GetTime() - lastExit < Ex.EXIT_GAP then return end
    lastExit = GetTime()
    if ns.Sync then ns.Sync.Hello(false) end
end

-- For the status line (the sibling's /warpath share status prints it):
-- last sync (a time() or nil), the relayer it came from, log messages
-- waiting to go out, refusals had, requests refused while busy, messages
-- for another circle dropped, replies sent and kept quiet.
function Ex.Status()
    local r = round
    return { last = stats.last, relayer = stats.relayer, waiting = Wire().Count("L"), refused = stats.refused,
        busy = stats.busy, otherCircle = stats.circle, replies = stats.replies, quiet = stats.quiet,
        asks = stats.asks, served = stats.served, lost = stats.lost, bad = stats.bad,
        state = r and r.state or "idle", serving = serving and serving.name or nil }
end

-- For tests.
function Ex.Round() return round end
function Ex.Reset()
    round, serving, heard, asked, partial, lastExit = nil, nil, {}, {}, {}, -1000
    for k in pairs(stats) do stats[k] = type(stats[k]) == "number" and 0 or nil end
end

ns.Exchange = Ex
