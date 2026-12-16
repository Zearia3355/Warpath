-- Warpath: CampShare (3.9.0)
-- Sending a whole campaign, its replay included, to another player
-- (docs/design/campaign-sharing.md). Nothing arrives that wasn't asked for:
-- the Share line carries "[Warpath: Name - Title, Dec 14]"; a Warpath reader
-- sees it as a link, and clicking asks the sender's game for that campaign,
-- which comes in pieces by whisper behind every live message.
--
-- Joe, 2026-12-16: the whole campaign goes, route and all, but never
-- automatically: only a campaign you pressed Share on, and only to the
-- people you shared it with (your guild, your group, the one you whispered,
-- or anyone nearby for Say).
--
-- Wire (whispers, "1|C|<kind>|..."; 3.8.6 and older ignore it):
--   R|<link>                 ask for the campaign the link names
--   N|<link>|<why>           no: gone, busy, not yours to ask for, too big
--   H|<id>|<pieces>|<bytes>|<link>   it's coming, in this many pieces
--   P|<id>|<nnn>|<data>      a piece (nnn from 001; data Wire-encoded)
--   G|<link>                 got it (receiver to sender)
--   Y|<link>                 replayed it (receiver to sender, the first time)
--
-- Saved:
--   on your campaign  c.sent = { { w = "guild"|"party"|"say"|"whisper", to, at, text } }
--                     c.got = { [name] = time }, c.seen = { [name] = time }
--                     (a campaign with c.sent is kept past the 30-campaign limit)
--   account-wide      WarpathGlobal.shared[faction] = { recv = { entry, ... } }
--                     entry = { from, class, at, text, title, c, new, replays }
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Print, Secret = ns.Print, ns.Secret

local db, gdb, cfg, myName
ns.OnBind(function() db, gdb, cfg, myName = ns.db, ns.gdb, ns.cfg, ns.myName end)

local CS = { VERSION = 1, KEEP = 20, MAX_BYTES = 90000, MAX_PIECES = 400, WAIT = 20, STALL = 90, OUT = 3 }
ns.CampShare = CS

local floor, concat, format = math.floor, table.concat, string.format
local HEAD = "1|C|"

local function Key(s)
    if type(s) ~= "string" or Secret(s) then return "" end
    return (s:gsub("%-.*$", ""):gsub("[%s%-]", ""):lower())
end
CS.Key = Key
local function Short(name) return ((ns.DisplayName(name) or name or "?"):match("^%S+")) or "?" end
CS.Short = Short

---------------------------------------------------------------------------
-- Packing: a campaign as one string and back. Data only, never code.
--   i<int>;  n<number>;  s<len>:<bytes>  T  F  { key value ... }
---------------------------------------------------------------------------

local function Enc(v, out)
    local t = type(v)
    if t == "number" then
        if v == floor(v) and v > -2^31 and v < 2^31 then out[#out + 1] = "i" .. format("%d", v) .. ";"
        else out[#out + 1] = "n" .. format("%.6g", v) .. ";" end
    elseif t == "string" then
        out[#out + 1] = "s" .. #v .. ":" .. v
    elseif t == "boolean" then
        out[#out + 1] = v and "T" or "F"
    elseif t == "table" then
        out[#out + 1] = "{"
        for k, x in pairs(v) do
            local kt, xt = type(k), type(x)
            if (kt == "string" or kt == "number") and (xt == "string" or xt == "number" or xt == "boolean" or xt == "table") then
                Enc(k, out)
                Enc(x, out)
            end
        end
        out[#out + 1] = "}"
    end
end

function CS.Encode(v)
    local out = {}
    Enc(v, out)
    return concat(out)
end

-- nil for anything malformed or too big, never an error.
function CS.Decode(s)
    if type(s) ~= "string" or #s > CS.MAX_BYTES then return nil end
    local i, n, nodes = 1, #s, 0
    local Read
    function Read(depth)
        nodes = nodes + 1
        if nodes > 40000 or depth > 6 or i > n then return nil, false end
        local ch = s:sub(i, i)
        if ch == "i" or ch == "n" then
            local e = s:find(";", i + 1, true)
            if not e or e - i > 24 then return nil, false end
            local v = tonumber(s:sub(i + 1, e - 1))
            if not v or v ~= v or v == math.huge or v == -math.huge then return nil, false end
            i = e + 1
            return v, true
        elseif ch == "s" then
            local c = s:find(":", i + 1, true)
            if not c or c - i > 7 then return nil, false end
            local len = tonumber(s:sub(i + 1, c - 1))
            if not len or len < 0 or len > 8000 or c + len > n then return nil, false end
            local v = s:sub(c + 1, c + len)
            i = c + len + 1
            return v, true
        elseif ch == "T" or ch == "F" then
            i = i + 1
            return ch == "T", true
        elseif ch == "{" then
            i = i + 1
            local t = {}
            while true do
                if i > n then return nil, false end
                if s:sub(i, i) == "}" then i = i + 1 return t, true end
                local k, ok = Read(depth + 1)
                if not ok or (type(k) ~= "string" and type(k) ~= "number") then return nil, false end
                local v
                v, ok = Read(depth + 1)
                if not ok then return nil, false end
                t[k] = v
            end
        end
        return nil, false
    end
    local v, ok = Read(1)
    if not ok or i ~= n + 1 then return nil end
    return v
end

---------------------------------------------------------------------------
-- What a campaign may hold when it arrives: everything is rebuilt from the
-- fields Warpath knows, with sizes, counts and ranges checked.
---------------------------------------------------------------------------

local function Num(v, lo, hi) return type(v) == "number" and v >= lo and v <= hi and v or nil end
local function Text(v, max) return type(v) == "string" and #v <= (max or 64) and not v:find("[%z\1-\31]") and v or nil end

local TOP_NUM = { start = true, stop = true, played = true, kills = true, deaths = true, best = true, streak = true,
    yards = true, sightings = true, avenged = true, grudges = true, bestZone = true }
-- a kill or death: short keys of plain values; screenshots are the sender's, so they stay home
local DROP = { shot = true }

local function Entry(e)
    if type(e) ~= "table" then return nil end
    local out, n = {}, 0
    for k, v in pairs(e) do
        if type(k) == "string" and #k <= 8 and not DROP[k] then
            local ok = (type(v) == "number" and v == v and math.abs(v) < 2^40) or Text(v, 80) or type(v) == "boolean"
            if ok then out[k] = v n = n + 1 end
            if n > 30 then return nil end
        end
    end
    if out.z and not Num(out.z, 0, 100000) then return nil end
    return out
end

local function List(t, max, fn)
    if type(t) ~= "table" then return {} end
    local out = {}
    for i = 1, math.min(#t, max) do
        local e = fn(t[i])
        if e then out[#out + 1] = e end
    end
    return out
end

function CS.Clean(c)
    if type(c) ~= "table" then return nil end
    local out = { zones = {}, kl = {}, dl = {}, cur = 0, shared = true }
    for k in pairs(TOP_NUM) do
        local v = Num(c[k], -2^40, 2^40)
        if v then out[k] = v end
    end
    if not Num(out.start, 1, 2^40) then return nil end
    out.stop = out.stop or out.start
    out.bestBy = Text(c.bestBy, 80)
    out.bestEnded = c.bestEnded == true or nil
    local nz = 0
    if type(c.zones) == "table" then
        for id, z in pairs(c.zones) do
            nz = nz + 1
            if nz > 200 then return nil end
            if Num(id, 1, 100000) and type(z) == "table" then
                out.zones[id] = { k = Num(z.k, 0, 100000) or 0, d = Num(z.d, 0, 100000) or 0 }
            end
        end
    end
    out.kl = List(c.kl, 200, Entry)
    out.dl = List(c.dl, 100, Entry)
    -- the way: LogPack strings, each one unpacking whole
    if type(c.path) == "table" and c.path.v == ns.Path.VERSION then
        local p, size = { v = ns.Path.VERSION }, 0
        for i = 1, #c.path do
            local rec = c.path[i]
            if type(rec) == "string" and #rec <= 20000 and ns.Path.Unpack(rec, out.start) then
                size = size + #rec
                if size > ns.Path.CAP then break end
                p[#p + 1] = rec
            end
        end
        if #p > 0 then out.path = p end
    end
    out.trips = List(c.trips, ns.Path.TRIPS, function(t)
        return type(t) == "table" and Num(t[1], 0, 2^40) and Num(t[2], 0, 10000000) and { t[1], t[2] } or nil
    end)
    out.other = List(c.other, ns.Path.OTHER, function(o)
        if type(o) ~= "table" then return nil end
        local e = { Num(o[1], 0, 2^40), Num(o[2], 0, 100000), Num(o[3], 0, 1), Num(o[4], 0, 1), Text(o[5], 40) }
        return e[1] and e[2] and e or nil
    end)
    return out
end

---------------------------------------------------------------------------
-- Offering: the link in the Share line, and who may ask for it
---------------------------------------------------------------------------

-- "Lethality - The Felwood Skirmish, Dec 14": what the link names.
function CS.LinkText(c)
    local s = ns.Campaign.Summary(c)
    return format("%s - %s, %s", Short(myName), s.title, date("%b %d", c.start or time()):gsub(" 0", " "))
end
function CS.Link(c) return "[Warpath: " .. CS.LinkText(c) .. "]" end

-- Press Share: remember who it went to, so they (and only they) can ask.
function CS.Offered(c, where, target)
    if not c or c.sample then return end
    c.sent = c.sent or {}
    local text = CS.LinkText(c)
    table.insert(c.sent, 1, { w = where, to = where == "whisper" and target or nil, at = time(), text = text })
    while #c.sent > 20 do table.remove(c.sent) end
end

local function InGroup(name)
    local k = Key(name)
    if IsInRaid and IsInRaid() then
        for i = 1, 40 do
            local n = UnitName("raid" .. i)
            if n and not Secret(n) and Key(n) == k then return true end
        end
    else
        for i = 1, 4 do
            local n = UnitName("party" .. i)
            if n and not Secret(n) and Key(n) == k then return true end
        end
    end
    return false
end

local function Allowed(name, offer)
    if offer.w == "say" then return true end
    if offer.w == "whisper" then return Key(offer.to) == Key(name) end
    if offer.w == "party" then return InGroup(name) end
    if offer.w == "guild" then return ns.Roster and ns.Roster.Known(name) and true or false end
    return false
end

local function Mine()
    local all = {}
    if db and db.campaign then all[1] = db.campaign end
    for _, c in ipairs(db and db.campaigns or {}) do all[#all + 1] = c end
    return all
end

-- Your campaign the link names, if it was offered to name.
local function Offer(text, name)
    local found
    for _, c in ipairs(Mine()) do
        for _, o in ipairs(c.sent or {}) do
            if o.text == text then
                found = found or "notyours"
                if Allowed(name, o) then return c end
            end
        end
    end
    return nil, found or "gone"
end
CS.Offer = Offer

---------------------------------------------------------------------------
-- Sending and receiving
---------------------------------------------------------------------------

local function Send(msg, to, prio)
    if not ns.Wire then return false end
    return ns.Wire.Send(msg, "WHISPER", to, prio or ns.Wire.NORMAL, nil, "CS")
end

-- Campaigns go through the guild's send queue, so guild sharing must be on.
local function CanSend() return cfg and cfg.share and true or false end
CS.CanSend = CanSend

local outgoing, out = {}, 0      -- id -> { c, to, text }
local asking = {}                -- sender key -> { name, text, at }
local incoming = {}              -- id -> { from, text, n, bytes, parts, got, at }
CS.stats = { sent = 0, got = 0, refused = 0 }

local ID = "abcdefghijkmnopqrstuvwxyz23456789"
local function NewId()
    local t = {}
    for i = 1, 4 do local r = math.random(#ID) t[i] = ID:sub(r, r) end
    return concat(t)
end

-- The campaign as it goes: the campaign and who it's from.
function CS.Packet(c)
    local foe = ns.faction and ns.faction.foe
    local _, cls = UnitClass("player")
    return CS.Encode({ v = CS.VERSION, from = myName, class = cls, foe = foe, title = ns.Campaign.Summary(c).title, c = CS.Clean(c) })
end

local function Pieces(data, id)
    local W = ns.Wire
    local pad = HEAD .. "P|" .. id .. "|000|"
    local parts = W.Split(pad, data)
    if not parts then return nil end
    for i, p in ipairs(parts) do parts[i] = format("%sP|%s|%03d|%s", HEAD, id, i, p:sub(#pad + 1)) end
    return parts
end
CS.Pieces = Pieces

local function Serve(name, text)
    local c, why = Offer(text, name)
    if not c then Send(HEAD .. "N|" .. text .. "|" .. why, name) CS.stats.refused = CS.stats.refused + 1 return end
    if out >= CS.OUT then Send(HEAD .. "N|" .. text .. "|busy", name) return end
    local data = CS.Packet(c)
    local id = NewId()
    local parts = Pieces(data, id)
    if not parts or #parts > CS.MAX_PIECES then Send(HEAD .. "N|" .. text .. "|toobig", name) return end
    outgoing[id] = { c = c, to = name, text = text }
    out = out + 1
    Send(format("%sH|%s|%d|%d|%s", HEAD, id, #parts, #data, text), name)
    for i, p in ipairs(parts) do
        local last = i == #parts
        ns.Wire.Send(p, "WHISPER", name, ns.Wire.BULK, last and function(ok)
            out = math.max(0, out - 1)
            if ok then CS.stats.sent = CS.stats.sent + 1 end
        end or nil, "CS")
    end
end

local function Faction()
    local f = UnitFactionGroup and UnitFactionGroup("player") or "?"
    return (f == "Alliance" or f == "Horde") and f or "?"
end

-- Received campaigns of this faction, newest first.
function CS.Store(create)
    if not gdb then return { recv = {} } end
    if not gdb.shared then
        if not create then return { recv = {} } end
        gdb.shared = { v = 1 }
    end
    local f = Faction()
    local st = gdb.shared[f]
    if not st then
        st = { recv = {} }
        if create then gdb.shared[f] = st end
    end
    return st
end

local function Keep(from, pk, text)
    local p = CS.Decode(pk)
    if type(p) ~= "table" then return nil, "damaged" end
    local c = CS.Clean(p.c)
    if not c then return nil, "damaged" end
    local st = CS.Store(true)
    for i = #st.recv, 1, -1 do
        local r = st.recv[i]
        if Key(r.from) == Key(from) and r.c and r.c.start == c.start then table.remove(st.recv, i) end
    end
    local cls = Text(p.class, 16)
    local e = { from = from, class = cls and cls:upper() or nil, at = time(), text = text, title = Text(p.title, 80) or "A campaign",
        foe = (p.foe == "Alliance" or p.foe == "Horde") and p.foe or nil, c = c, new = true, replays = 0 }
    table.insert(st.recv, 1, e)
    while #st.recv > CS.KEEP do table.remove(st.recv) end
    return e
end
CS.Keep = Keep

local function Arrived(t)
    local parts = {}
    for i = 1, t.n do
        local p = t.parts[i]
        if not p then return end
        parts[i] = p
    end
    incoming[t.id] = nil
    local data = ns.Wire.Decode(concat(parts))
    local e = data and #data == t.bytes and Keep(t.from, data, t.text)
    if not e then Print(format("the campaign from %s arrived damaged; ask them to share it again.", Short(t.from))) return end
    CS.stats.got = CS.stats.got + 1
    Send(HEAD .. "G|" .. t.text, t.from)
    Print(format("%s's campaign, %s, is in your chronicle: Campaigns, Shared.", Short(t.from), e.title))
    if ns.Chronicle and ns.Chronicle.ShowShared and not InCombatLockdown() then ns.Chronicle.ShowShared(e) end
end

local function Mark(text, name, field)
    for _, c in ipairs(Mine()) do
        for _, o in ipairs(c.sent or {}) do
            if o.text == text then
                c[field] = c[field] or {}
                c[field][ns.DisplayName(name) or name] = time()
                return c
            end
        end
    end
end

local REFUSED = {
    gone = "%s no longer has that campaign.",
    notyours = "%s didn't share that campaign with you.",
    busy = "%s is sending other campaigns; try again in a minute.",
    toobig = "that campaign of %s's is too big to send.",
}

-- text: the whole message, from a whisper; name: the sender's full name.
function CS.OnMessage(text, name)
    if type(text) ~= "string" or type(name) ~= "string" then return end
    local kind = text:sub(5, 5)
    local rest = text:sub(7)
    if kind == "R" then
        local link = Text(rest, 200)
        if link and CanSend() then Serve(name, link) end
    elseif kind == "N" then
        local a = asking[Key(name)]
        if not a then return end
        asking[Key(name)] = nil
        local why = rest:match("|(%w+)$")
        Print(format(REFUSED[why] or "%s couldn't send that campaign.", Short(name)))
    elseif kind == "H" then
        local id, n, bytes, link = rest:match("^(%w+)|(%d+)|(%d+)|(.+)$")
        local a = asking[Key(name)]
        n, bytes = tonumber(n), tonumber(bytes)
        if not (a and id and n and bytes and link == a.text) then return end
        if n < 1 or n > CS.MAX_PIECES or bytes > CS.MAX_BYTES then return end
        asking[Key(name)] = nil
        incoming[id] = { id = id, from = name, text = link, n = n, bytes = bytes, parts = {}, got = 0, at = GetTime() }
        Print(format("receiving %s's campaign (%d pieces, about %d seconds)...", Short(name), n, n + 2))
    elseif kind == "P" then
        local id, i, data = rest:match("^(%w+)|(%d+)|(.*)$")
        local t = id and incoming[id]
        i = tonumber(i)
        if not (t and i and Key(t.from) == Key(name) and i >= 1 and i <= t.n) then return end
        if not t.parts[i] then t.got = t.got + 1 end
        t.parts[i], t.at = data, GetTime()
        if t.got == t.n then Arrived(t) end
    elseif kind == "G" then
        Mark(Text(rest, 200) or "", name, "got")
    elseif kind == "Y" then
        Mark(Text(rest, 200) or "", name, "seen")
    end
end

-- Ask sender (a full name) for the campaign the link names.
function CS.Fetch(sender, text)
    if not sender or not text then return end
    if ns.IsMe(sender) then
        for _, c in ipairs(Mine()) do
            for _, o in ipairs(c.sent or {}) do
                if o.text == text then if ns.Chronicle then ns.Chronicle.Open() end return end
            end
        end
        return
    end
    for _, r in ipairs(CS.Store().recv) do
        if r.text == text and Key(r.from) == Key(sender) then
            if ns.Chronicle and ns.Chronicle.ShowShared then ns.Chronicle.ShowShared(r) end
            return
        end
    end
    if not CanSend() then Print("turn on sharing (Settings, Sharing) to receive campaigns.") return end
    if S.inInstance then Print("you can receive campaigns once you're out of here.") return end
    local k = Key(sender)
    if asking[k] and GetTime() - asking[k].at < CS.WAIT then return end
    asking[k] = { name = sender, text = text, at = GetTime() }
    Send(HEAD .. "R|" .. text, sender, ns.Wire.NORMAL)
    Print(format("asking %s for %s...", Short(sender), (text:match(" %- (.+)$") or "the campaign")))
    C_Timer.After(CS.WAIT, function()
        local a = asking[k]
        if a and a.text == text then
            asking[k] = nil
            Print(format("no answer from %s: they may be offline, or not on Warpath 3.9.0 yet.", Short(sender)))
        end
    end)
end

-- Pieces that stopped coming (the sender logged off, a battleground).
function CS.Tick()
    local now = GetTime()
    for id, t in pairs(incoming) do
        if now - t.at > CS.STALL then
            incoming[id] = nil
            Print(format("%s's campaign stopped arriving; ask again when they're about.", Short(t.from)))
        end
    end
end

-- Replay a received campaign; the first time, tell its sender.
function CS.Replay(r)
    if not r or not r.c then return end
    if ns.Replay and ns.Replay.PlayCampaign then
        if not ns.Replay.PlayCampaign(r.c, Short(r.from)) then return end
    end
    r.replays = (r.replays or 0) + 1
    if r.replays == 1 and r.text and CanSend() then Send(HEAD .. "Y|" .. r.text, r.from) end
end

function CS.Remove(r)
    local st = CS.Store()
    for i, x in ipairs(st.recv) do if x == r then table.remove(st.recv, i) return true end end
end

-- Your shared campaigns, newest first.
function CS.Sent()
    local out = {}
    for _, c in ipairs(Mine()) do if c.sent and c.sent[1] then out[#out + 1] = c end end
    table.sort(out, function(a, b) return (a.sent[1].at or 0) > (b.sent[1].at or 0) end)
    return out
end

-- Everyone who replayed (or at least received) one of yours.
function CS.Count(map)
    local n = 0
    for _ in pairs(map or {}) do n = n + 1 end
    return n
end

---------------------------------------------------------------------------
-- The link in chat: "[Warpath: ...]" in a guild, party, say or whisper line
-- becomes clickable for a Warpath reader (where the client has addon links)
---------------------------------------------------------------------------

local seen, seenN, seenKey = {}, 0, {}
local LINKS = EventRegistry and EventRegistry.RegisterCallback and LinkUtil and true or false
CS.LINKS = LINKS
local hinted

local function Filter(_, event, msg, author, ...)
    if type(msg) ~= "string" or Secret(msg) or type(author) ~= "string" or Secret(author) then return false end
    -- a whisper you sent shows the one you sent it to: the link is yours
    local from = event == "CHAT_MSG_WHISPER_INFORM" and (myName or author) or author
    if not msg:find("[Warpath: ", 1, true) then return false end
    local new = msg:gsub("%[Warpath: ([^%]|]+)%]", function(inner)
        local k = from .. "\0" .. inner
        local n = seenKey[k]
        if not n then
            seenN = seenN + 1
            n = seenN
            seenKey[k], seen[n] = n, { from, inner }
            seen.last = seen.last or {}
            seen.last[Key(from)] = n
        end
        if not LINKS then return nil end
        return format("|cff71d5ff|Haddon:Warpath:camp:%d|h[Warpath: %s]|h|r", n, inner)
    end)
    if not LINKS and not hinted and not ns.IsMe(from) then
        hinted = true
        C_Timer.After(0.1, function() Print(format("type /warpath chronicle get %s to receive that campaign.", Short(from))) end)
    end
    return false, new, author, ...
end
CS.Filter = Filter

-- /warpath chronicle get <name>: the last campaign that name linked
function CS.GetFrom(name)
    local n = seen.last and seen.last[Key(name or "")]
    if not n then Print("no campaign link from " .. (name or "them") .. " this session.") return end
    CS.Fetch(seen[n][1], seen[n][2])
end

local EVENTS = { "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID",
    "CHAT_MSG_RAID_LEADER", "CHAT_MSG_SAY", "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM" }

function CS.Setup()
    if CS.ready then return end
    CS.ready = true
    local add = (ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter) or ChatFrame_AddMessageEventFilter
    if add then for _, e in ipairs(EVENTS) do pcall(add, e, Filter) end end
    if LINKS then
        pcall(EventRegistry.RegisterCallback, EventRegistry, "SetItemRef", function(_, link)
            if type(link) ~= "string" then return end
            local n = tonumber(link:match("^addon:Warpath:camp:(%d+)$") or "")
            if n and seen[n] then CS.Fetch(seen[n][1], seen[n][2]) end
        end, CS)
    end
    C_Timer.NewTicker(5, CS.Tick)
end
