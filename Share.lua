-- Warpath: Share
local ADDON, ns = ...
local C, S = ns.C, ns.S
local Cell, MapName, Print, Secret, shared = ns.Cell, ns.MapName, ns.Print, ns.Secret, ns.shared

local db, gdb, cfg, faction, foe, myName, myFull
ns.OnBind(function()
    db, gdb, cfg, faction, foe, myName, myFull = ns.db, ns.gdb, ns.cfg, ns.faction, ns.foe, ns.myName, ns.myFull
end)

local shareSeen, senderSeen, dupSeen, lastSweep = {}, {}, {}, 0

---------------------------------------------------------------------------
-- Sharing (opt in). Sends: an enemy was seen here; I scored a kill or died
-- here (from 3.7 with the victim's or killer's name, the multi-kill tier and
-- feat, for the kill line); and, when asked, your battle haze (Sync.lua).
-- Never your trail.
---------------------------------------------------------------------------

local shareStats = { sent = 0, refused = 0, got = 0, lastRefusal = nil }
local Wire, Roster = {}, {} -- the send queue and wire encoding; who's in the guild (below)

-- extra: fields appended after the position (3.7 kill and death details).
-- Older versions read the first five fields and ignore the rest.
local function Share(kind, mapID, x, y, force, extra)
    if not cfg.share then return end
    -- Sightings: at most one per map cell a minute. Kills and deaths are
    -- always sent (until 3.6.1 a second kill or death in the same spot
    -- within a minute was silently not shared).
    if kind == "S" and not force then
        local key = kind .. mapID .. ":" .. Cell(x, y, C.SW, C.SH)
        local now = GetTime()
        if shareSeen[key] and now - shareSeen[key] < 60 then return end
        shareSeen[key] = now
    end
    local msg = ("%s|%s|%d|%.4f|%.4f"):format(C.PROTO, kind, mapID, x, y)
    if extra and extra ~= "" then msg = msg .. "|" .. extra end
    if #msg > 250 then msg = msg:sub(1, 250) end
    -- Sightings wait behind everything else and at most 10 at a time; kills,
    -- deaths and test pings go first and are kept until sent (guild sync:
    -- until 3.8.5 the queue held 12 and was emptied on entering an instance).
    local prio, tag = Wire.LIVE, kind
    if kind == "S" then
        if Wire.Count("S") >= 10 then return end
        prio = Wire.NORMAL
    end
    if IsInGuild() then Wire.Send(msg, "GUILD", nil, prio, nil, tag) end
    if IsInRaid() then
        Wire.Send(msg, "RAID", nil, prio, nil, tag)
    elseif IsInGroup() then
        Wire.Send(msg, "PARTY", nil, prio, nil, tag)
    end
end

-- Everything goes out through the send queue (Wire.Pump, below).
local function FlushShare() Wire.Pump() end

-- The sender as one key: "Name-Realm", or the name exactly as the client
-- gives it when there's no realm to add (WoW Forever: "First Last").
-- 3.7.0 appended an empty realm ("First Last-"), so whispers back failed.
-- One kill, said once (3.8.3). When several guildmates get credit for the
-- same enemy, each sends a kill; the first report (or your own kill) prints
-- and pins, later ones of the same enemy fold into it. Same enemy: same name
-- on the same map within KILL_SAME s; a sender with no victim name (before
-- 3.7) matches by place, within KILL_NEAR of the map and KILL_NONAME s. Only
-- different reporters fold: one guildmate's two kills are two kills. Each
-- guildmate's haze still counts it (their fight).
-- 3.8.4: the line waits KILL_HOLD s, so everyone who reports the kill in
-- that time is named on it ("(with Ann Lee)"), and on its pin. A report
-- after the line printed is still folded, unnamed.
local KILL_SAME, KILL_NONAME, KILL_NEAR, KILL_HOLD = 30, 10, 0.015, 2
local recentKills = {} -- { v = victim (lower case, no realm) or nil, map, x, y, at, by, who, with, line, pin, said }

-- Class tokens a kill message may carry (3.8.5). Anything else, a message
-- cut short at 250 characters say, reads as unknown.
local VICTIM_CLASS = { WARRIOR = true, PALADIN = true, HUNTER = true, ROGUE = true, PRIEST = true,
    SHAMAN = true, MAGE = true, WARLOCK = true, DRUID = true }

local function VictimKey(name)
    if type(name) ~= "string" or name == "" then return nil end
    return (name:gsub("%-.*$", "")):lower()
end

local function SameKill(v, mapID, x, y, by)
    local now = GetTime()
    for i = #recentKills, 1, -1 do
        if now - recentKills[i].at > KILL_SAME then table.remove(recentKills, i) end
    end
    for _, e in ipairs(recentKills) do
        if e.map == mapID and e.by ~= by then
            if v and e.v then
                if e.v == v then return e end
            elseif now - e.at <= KILL_NONAME then
                local dx, dy = e.x - x, e.y - y
                if dx * dx + dy * dy <= KILL_NEAR * KILL_NEAR then return e end
            end
        end
    end
end

-- "Ann", "Ann and Bob", "Ann, Bob and Cid". max: at most that many names,
-- the rest counted ("Ann, Bob, Cid and 7 others").
local function JoinNames(list, max)
    if #list <= 1 then return list[1] or "" end
    if max and #list > max + 1 then
        return table.concat(list, ", ", 1, max) .. (" and %d others"):format(#list - max)
    end
    return table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list]
end
ns.JoinNames = JoinNames

local function SayKill(e)
    e.said = true
    if e.line then
        -- three names at most in chat; the pin's tooltip has them all
        Print(#e.with > 0 and (e.line .. " (with " .. JoinNames(e.with, 3) .. ")") or e.line)
    end
end

-- A kill reported (by: the reporter's full name; nil: you). who: the name
-- to show; line: the chat line to print, or nil (or set .line on the
-- record before the timer fires); pin: its mark, if already made. True when someone else already reported this kill: the reporter is
-- added to its line (if not yet printed) and its pin. Otherwise remembers
-- it, schedules its line and returns false plus its record (set .pin).
-- Your own kill arriving after a guildmate's report takes that report's pin
-- off the map: your own mark is there, and names them.
local function NoteKill(victim, mapID, x, y, by, who, line, pin)
    local v = VictimKey(victim)
    by = by or ""
    local e = SameKill(v, mapID, x, y, by)
    if e then
        if by == "" and pin then
            if e.pin then
                local list = db.maps[mapID] and db.maps[mapID].gmarks or {}
                for i = #list, 1, -1 do if list[i] == e.pin then table.remove(list, i) S.dirty = true break end end
            end
            local names = { e.who }
            for _, n in ipairs(e.with) do names[#names + 1] = n end
            e.pin, pin.with = pin, names
        elseif e.pin then
            e.pin.with = e.pin.with or {}
            table.insert(e.pin.with, who)
            S.dirty = true
        end
        if not e.said then table.insert(e.with, who) end
        return true
    end
    e = { v = v, map = mapID, x = x, y = y, at = GetTime(), by = by, who = who, with = {}, line = line, pin = pin }
    recentKills[#recentKills + 1] = e
    C_Timer.After(KILL_HOLD, function() SayKill(e) end)
    return false, e
end

local function FullSender(sender)
    if sender:find("-", 1, true) or sender:find(" ", 1, true) then return sender end
    local realm = GetNormalizedRealmName and GetNormalizedRealmName()
    if type(realm) == "string" and realm ~= "" then return sender .. "-" .. realm end
    return sender
end
ns.FullSender = FullSender

-- 3.7.10 diagnostics: what reaches the client and why anything is dropped,
-- shown by /warpath share status. Counts this session only; nothing saved.
local diag = { all = 0, allInside = 0, ours = 0, oursInside = 0, unreadable = 0, unreadableInside = 0,
    secretPrefix = 0, own = 0, dup = 0, folded = 0, bad = 0, off = 0, errors = 0, lockdownSeen = 0, channels = {} }
local function Lockdown()
    local f = C_ChatInfo and C_ChatInfo.InChatMessagingLockdown
    if not f then return nil end
    local ok, v = pcall(f)
    if ok and not Secret(v) then return v == true end
end

---------------------------------------------------------------------------
-- The guild roster (guild sync): who may whisper you Warpath messages.
-- Whispers are accepted only from someone on the roster; until the roster
-- has loaded they're held, not accepted (up to HOLD_FOR s). Kills and deaths
-- from a group member who isn't a guildmate still pin and print, flagged
-- (g.ng) so they're never filed in the guild's log. Names compare as
-- ns.IsMe compares them: no realm, spaces, dashes or case.
---------------------------------------------------------------------------
local HOLD_FOR, HOLD_MAX = 60, 100
local held = {}
Roster.set, Roster.online, Roster.names, Roster.info, Roster.loaded, Roster.asked = {}, {}, {}, {}, false, -1000

local function NameKey(s)
    if type(s) ~= "string" or Secret(s) then return "" end
    return (s:gsub("%-.*$", ""):gsub("[%s%-]", ""):lower())
end
Roster.Key = NameKey

-- Ask the client for the roster (it answers with GUILD_ROSTER_UPDATE), at
-- most every 15 s.
function Roster.Ask()
    if not (IsInGuild and IsInGuild()) then return end
    local now = GetTime()
    if now - Roster.asked < 15 then return end
    Roster.asked = now
    if C_GuildInfo and C_GuildInfo.GuildRoster then pcall(C_GuildInfo.GuildRoster)
    elseif GuildRoster then pcall(GuildRoster) end
end

-- True: on the roster. False: not. Nil: the roster hasn't loaded yet.
function Roster.Known(name)
    if not Roster.loaded then return nil end
    local k = NameKey(name)
    return k ~= "" and Roster.set[k] == true
end
-- The roster's own spelling of a typed name, or nil.
function Roster.Find(name)
    return Roster.loaded and Roster.names[NameKey(name)] or nil
end
-- False only when the roster says this guildmate is offline.
function Roster.Online(name)
    return Roster.online[NameKey(name)]
end

-- A guildmate's { zone, level, class } as the roster has them, or nil.
function Roster.Info(name)
    return Roster.info[NameKey(name)]
end
-- Hours since a guildmate was last on (0: within the hour), or nil.
function Roster.HoursAway(name)
    local e = Roster.info[NameKey(name)]
    if not (e and GetGuildRosterLastOnline) then return nil end
    local ok, y, m, d, h = pcall(GetGuildRosterLastOnline, e.i)
    if not ok or type(h) ~= "number" or Secret(h) then return nil end
    return (((y or 0) * 12 + (m or 0)) * 30.5 + (d or 0)) * 24 + h
end

-- "ok", "hold" (the roster hasn't loaded) or "drop" (a stranger's whisper).
-- Only whispers are checked: guild channel messages come from the guild.
function Roster.Accept(channel, sender)
    if channel ~= "WHISPER" then return "ok" end
    local k = Roster.Known(sender)
    if k == nil then return "hold" end
    if k then return "ok" end
    Roster.Ask() -- they may have just joined; the next whisper may pass
    return "drop"
end

-- Can a message on this channel from this sender be filed as the guild's?
-- GUILD: yes. A whisper, party or raid: only from someone on the roster.
function Roster.FromGuild(channel, sender)
    if channel == "GUILD" then return true end
    return Roster.Known(sender) == true
end

-- Dropped and held messages, for /warpath share status.
Roster.stats = { dropped = 0, held = 0, expired = 0, last = nil }
function Roster.Dropped(sender)
    Roster.stats.dropped = Roster.stats.dropped + 1
    Roster.stats.last = type(sender) == "string" and not Secret(sender) and sender or "?"
end

local Receive -- below
local function ReleaseHeld()
    local list = held
    held = {}
    for _, h in ipairs(list) do
        if Roster.loaded then
            local ok, err = pcall(Receive, h[1], h[2], h[3], h[4], true)
            if not ok then diag.errors, diag.lastError = diag.errors + 1, Secret(err) and "(unreadable)" or tostring(err) end
        else Roster.stats.expired = Roster.stats.expired + 1 Roster.Dropped(h[4]) end
    end
end

local function Hold(prefix, text, channel, sender)
    if #held >= HOLD_MAX then Roster.Dropped(sender) return end
    held[#held + 1] = { prefix, text, channel, sender }
    Roster.stats.held = Roster.stats.held + 1
    if #held == 1 then C_Timer.After(HOLD_FOR, ReleaseHeld) end
    Roster.Ask()
end
Roster.Held = function() return #held end

function Roster.Refresh()
    if not (IsInGuild and IsInGuild() and GetNumGuildMembers and GetGuildRosterInfo) then return end
    local ok, n = pcall(GetNumGuildMembers)
    if not ok or type(n) ~= "number" or Secret(n) or n <= 0 then return end
    local set, online, names, info = {}, {}, {}, {}
    for i = 1, n do
        local ok2, name, _, _, lv, _, zone, _, _, on, _, class = pcall(GetGuildRosterInfo, i)
        if ok2 and type(name) == "string" and not Secret(name) then
            local k = NameKey(name)
            if k ~= "" then
                set[k], names[k] = true, (name:gsub("%-$", ""))
                if not Secret(on) then online[k] = on and true or false end
                info[k] = { i = i, zone = type(zone) == "string" and not Secret(zone) and zone ~= "" and zone or nil,
                    level = type(lv) == "number" and not Secret(lv) and lv > 0 and lv or nil,
                    class = type(class) == "string" and not Secret(class) and class or nil }
            end
        end
    end
    Roster.set, Roster.online, Roster.names, Roster.info, Roster.loaded = set, online, names, info, true
    if #held > 0 then ReleaseHeld() end
    if ns.Mugs and ns.Mugs.OnRoster then pcall(ns.Mugs.OnRoster) end
    -- whatever waits for a guildmate the roster shows offline goes
    for _, key in ipairs(Wire.Targets()) do
        if online[key] == false then Wire.DropTarget(key, "went offline") end
    end
end

---------------------------------------------------------------------------
-- Wire: the one send queue (guild sync). Everything Warpath sends goes
-- through Wire.Send. The client allows a short burst of addon messages and
-- then about one a second (RATE, BURST: one place to change once phase 0 has
-- measured Forever's real limit); a message it refuses is kept and tried
-- again after a pause, never dropped silently. Live kills, deaths and test
-- pings go first, then hellos and sightings, then history and log messages,
-- taken in turn per recipient so one big catch-up doesn't starve another,
-- and always leaving RESERVE messages of the burst for a live kill. Nothing
-- is sent inside an instance or with sharing off; what's waiting is kept
-- for leaving, except sightings, which are stale by then.
--
--   Wire.Send(msg, channel, target, prio, done, tag) -> queued?
--       channel "GUILD", "PARTY", "RAID" or "WHISPER" (target: a name);
--       prio Wire.LIVE / NORMAL / BULK; done(ok, why) once it's sent (true)
--       or dropped (false, the reason); tag: a label for Count/DropTag.
--   Wire.Pending([target]) -> messages waiting (for one recipient)
--   Wire.Pump()            -> send what the rate allows (every tick)
---------------------------------------------------------------------------
Wire.LIVE, Wire.NORMAL, Wire.BULK = 1, 2, 3
-- 3.9.0: allies' whispers (Allies.lua) wait behind every guild message, and
-- one the client refuses is tried again only while it's the rate (3, 8),
-- three times at most, then dropped: they're unproven in this game, and
-- guild sharing must go on the same if every one of them fails.
Wire.ALLY = 4
Wire.RATE, Wire.BURST, Wire.RESERVE = 1, 10, 3       -- messages a second, burst, kept for live
Wire.MAX_LEN = 255                                   -- bytes in one addon message
Wire.CAP = { 200, 100, 400, 300 }                    -- waiting per priority (bulk: per recipient)
Wire.MAX_TRIES, Wire.MAX_PAUSE = 30, 30
Wire.stats = { sent = 0, refused = 0, dropped = 0, why = {}, codes = {} }

local queues = { {}, {}, {}, {} } -- [3] is bulk: target key -> list, in turn by `order`; [4] allies
local order, turn = {}, 0
local tokens, filled, pauseUntil, pause = Wire.BURST, nil, 0, 0

-- Result codes of C_ChatInfo.SendAddonMessage on newer clients (older ones
-- return true or false): 0 success; 3 throttled, 8 channel throttled,
-- 9 general error, 11 chat lockdown, false: tried again. 12: the target is
-- offline. Anything else can't succeed by trying again.
local GIVE_UP = { [1] = "invalid prefix", [2] = "invalid message", [4] = "invalid chat type", [5] = "not in a group",
    [6] = "target required", [7] = "invalid channel", [10] = "not in a guild", [12] = "went offline" }

local function TargetKey(item) return item.target and NameKey(item.target) or ("#" .. item.channel) end

local function Drop(item, why)
    local st = Wire.stats
    st.dropped = st.dropped + 1
    st.why[why] = (st.why[why] or 0) + 1
    if item.done then pcall(item.done, false, why) end
end

local MUG_TAGS = { MG = true, MN = true, AM = true }
local function IsMug(item) return item ~= nil and MUG_TAGS[item.tag] == true end

function Wire.Send(msg, channel, target, prio, done, tag)
    prio = prio or Wire.NORMAL
    local item = { msg = msg, channel = channel, target = target, prio = prio, done = done, tag = tag, tries = 0,
        ally = prio == Wire.ALLY or nil }
    if type(msg) ~= "string" or #msg == 0 or #msg > Wire.MAX_LEN then Drop(item, "too long") return false end
    if channel == "WHISPER" and (type(target) ~= "string" or ns.IsMe(target)) then
        if done then pcall(done, false, "to yourself") end
        return false
    end
    local q = queues[prio]
    if prio == Wire.BULK then
        local key = TargetKey(item)
        if not q[key] then q[key] = {} order[#order + 1] = key end
        q = q[key]
    end
    if #q >= Wire.CAP[prio] then Drop(item, "queue full") return false end
    if prio == Wire.ALLY and tag == "AM" then -- an ally's mug goes first in the ally queue
        local at = 1
        while q[at] and q[at].tag == "AM" do at = at + 1 end
        table.insert(q, at, item)
    elseif prio == Wire.ALLY and tag == "AL" then -- an ally's live kill goes before their catch-up
        local at = 1
        while q[at] and (q[at].tag == "AM" or q[at].tag == "AL") do at = at + 1 end
        table.insert(q, at, item)
    else
        q[#q + 1] = item
    end
    Wire.Pump()
    return true
end

local function Each(fn) -- fn(list) for every waiting list
    fn(queues[1]) fn(queues[2])
    for _, key in ipairs(order) do fn(queues[3][key]) end
    fn(queues[4])
end

function Wire.Pending(target)
    local n, key = 0, target and NameKey(target)
    Each(function(list)
        for _, item in ipairs(list) do
            if not key or (item.target and NameKey(item.target) == key) then n = n + 1 end
        end
    end)
    return n
end

-- live, normal and bulk waiting, and how many recipients have bulk waiting
function Wire.Counts()
    local b = 0
    for _, key in ipairs(order) do b = b + #queues[3][key] end
    return #queues[1], #queues[2], b, #order
end

function Wire.Count(tag)
    local n = 0
    Each(function(list) for _, item in ipairs(list) do if item.tag == tag then n = n + 1 end end end)
    return n
end

-- Remove waiting messages that match; each is counted as dropped, for why.
local function Remove(match, why)
    local n = 0
    Each(function(list)
        for i = #list, 1, -1 do
            if match(list[i]) then Drop(table.remove(list, i), why) n = n + 1 end
        end
    end)
    return n
end

function Wire.DropTarget(name, why)
    local key = NameKey(name)
    if key == "" then return 0 end
    return Remove(function(item) return item.target and NameKey(item.target) == key end, why or "went offline")
end
-- Messages waiting for one recipient (the items themselves, read only).
function Wire.Items(name)
    local key, out = NameKey(name), {}
    Each(function(list)
        for _, item in ipairs(list) do
            if item.target and NameKey(item.target) == key then out[#out + 1] = item end
        end
    end)
    return out
end
-- An ally's whispers waiting (3.9.0): dropped, their other messages kept.
function Wire.DropAlly(name, why)
    local key = NameKey(name)
    return Remove(function(item) return item.ally and item.target and NameKey(item.target) == key end, why or "dropped")
end
function Wire.DropTag(tag, why) return Remove(function(item) return item.tag == tag end, why or "dropped") end
function Wire.Clear(why) return Remove(function() return true end, why or "cleared") end

-- Recipients with whispers waiting, as name keys.
function Wire.Targets()
    local seen, out = {}, {}
    Each(function(list)
        for _, item in ipairs(list) do
            local k = item.target and NameKey(item.target)
            if k and not seen[k] then seen[k] = true out[#out + 1] = k end
        end
    end)
    return out
end

-- Entering an instance: sightings go (stale by the time you're out);
-- kills, deaths and history wait for leaving.
function Wire.EnterInstance()
    local n = Wire.DropTag("S", "entered an instance")
    return n + (Wire.DropTag("AS", "entered an instance") or 0) -- 3.9.0: allies' sightings
end

local function FirstMug(list)
    for i, item in ipairs(list) do
        if IsMug(item) then return list, i end
    end
end

-- The next list (and item index) to send from: live, then normal, then ally
-- live mugs (AM), then (while RESERVE of the burst is left for live) ally
-- live kills (AL), bulk recipients in turn, and remaining ally messages.
-- Inside an instance, only mug-tagged items (MG, MN, AM) dispatch.
local function Next(mugOnly)
    if mugOnly then
        local list, idx = FirstMug(queues[1])
        if list then return list, idx end
        list, idx = FirstMug(queues[2])
        if list then return list, idx end
        return FirstMug(queues[4])
    end
    if queues[1][1] then return queues[1], 1 end
    if queues[2][1] then return queues[2], 1 end
    if queues[4][1] and queues[4][1].tag == "AM" then return queues[4], 1 end
    if tokens < 1 + Wire.RESERVE then return end
    if queues[4][1] and queues[4][1].tag == "AL" then return queues[4], 1 end
    local bulk = queues[3]
    while #order > 0 do
        turn = turn % #order + 1
        local key = order[turn]
        if bulk[key] and bulk[key][1] then return bulk[key], 1 end
        bulk[key] = nil
        table.remove(order, turn)
        turn = turn - 1
    end
    if queues[4][1] then return queues[4], 1 end
end

-- The client's answer: "sent", "retry" or a reason to give up.
local function Attempt(item)
    ns.NoteSent(item.msg)
    local ok, res = pcall(C_ChatInfo.SendAddonMessage, C.COMM, item.msg, item.channel, item.target)
    tokens = tokens - 1
    if not ok then return "error" end
    if res == nil or res == true or res == 0 or Secret(res) then return "sent" end
    local code = tostring(res)
    item.code = res
    local st = Wire.stats
    st.refused = st.refused + 1
    st.codes[code] = (st.codes[code] or 0) + 1
    shareStats.refused = shareStats.refused + 1
    shareStats.lastRefusal = item.channel .. ": " .. code
    return GIVE_UP[res] or "retry"
end

local THROTTLE = { [3] = true, [8] = true, [11] = true } -- the client's rate or lockdown: everyone waits
local function AlliesOn() return ns.Allies ~= nil and ns.Allies.On() end
function Wire.Pump()
    if not cfg then return end
    local shareOn, alliesOn, mugOn = cfg.share, AlliesOn(), cfg.mugOn ~= false
    if not mugOn and Wire.Pending() > 0 then
        -- Turning off automatic mug offers stops outgoing M|n notes (MN),
        -- while keeping explicit manual raises and raise-backs (MG, AM) working.
        Remove(function(item) return item.tag == "MN" end, "mugs off")
    end
    if not shareOn and Wire.Pending() > 0 then
        Remove(function(item) return not item.ally and not IsMug(item) end, "sharing off")
    end
    if not alliesOn and #queues[4] > 0 then
        Remove(function(item) return item.ally and not IsMug(item) end, "allies off")
    end
    if not (shareOn or alliesOn or mugOn) and Wire.Count("MG") == 0 and Wire.Count("AM") == 0 then return end
    if Wire.held then return end
    local now = GetTime()
    tokens = math.min(Wire.BURST, tokens + (now - (filled or now)) * Wire.RATE)
    filled = now
    if now < pauseUntil then return end
    -- No check for chat lockdown first: whether Forever refuses sends during
    -- it is what phase 0 finds out; if it does, it answers 11 and we wait.
    while tokens >= 1 do
        local list, idx = Next(S.inInstance)
        if not list then return end
        local item = list[idx]
        local r = Attempt(item)
        if item.ally and ns.Allies then ns.Allies.Tried(item, r) end
        if r == "retry" and item.ally and not THROTTLE[item.code] then
            r = "refused" -- an ally's whisper the client won't take: dropped below, no pause
        elseif r == "retry" then
            item.tries = item.tries + 1
            local most = (item.ally and item.tag ~= "AM") and 3 or Wire.MAX_TRIES
            if item.tries >= most then table.remove(list, idx) Drop(item, "refused too often") end
            pause = math.min(Wire.MAX_PAUSE, pause > 0 and pause * 2 or 1)
            pauseUntil = now + pause
            return
        end
        table.remove(list, idx)
        if r == "sent" then
            pause = 0
            Wire.stats.sent = Wire.stats.sent + 1
            shareStats.sent = shareStats.sent + 1
            if item.done then pcall(item.done, true) end
        elseif r == "went offline" then
            Drop(item, r)
            Wire.DropTarget(item.target, r)
        else
            Drop(item, r)
        end
    end
end

-- Phase 0's rate test sends around the queue: Hold stops the queue, Spent
-- empties the burst afterwards so the queue starts from the client's state.
function Wire.Hold(on) Wire.held = on and true or nil end
function Wire.Spent() tokens, filled = 0, GetTime() end

---------------------------------------------------------------------------
-- Wire encoding (guild sync): packed bytes as addon message text, our own.
--   Wire.Encode(bytes) / Wire.Decode(text): by Wire.MODE, "escape" or "b64".
--   Escape: only the bytes addon messages can't carry (Wire.SetUnsafe, \0 to
--   start with; phase 0's bytetest says which) become ESC + a letter, about
--   1% bigger. Base 64: a third bigger, certain to work.
--   Wire.Split(header, payload[, max]): messages of at most max (255) bytes,
--   each header .. encoded piece, each decoding alone. payload: a string
--   (cut anywhere) or a list of records (never cut; a piece decodes to whole
--   records run together, so records need their own length or end mark).
-- Decode returns nil for anything malformed, never an error.
---------------------------------------------------------------------------
Wire.MODE = "escape" -- Claude's pick until phase 0 shows a byte doesn't survive

local ESC, escFor, byteFor, escClass
local CODES = "0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz"

-- list: byte values addon messages can't carry. ESC is the lowest byte not
-- in it; each unsafe byte and ESC itself become ESC + a letter or digit.
function Wire.SetUnsafe(list)
    local bad = {}
    for _, b in ipairs(list) do bad[b] = true end
    local esc
    for b = 1, 255 do if not bad[b] then esc = b break end end
    bad[esc] = true
    escFor, byteFor = {}, {}
    local codes, parts = {}, {}
    for i = 1, #CODES do
        local c = CODES:byte(i)
        if not bad[c] then codes[#codes + 1] = string.char(c) end
    end
    local n = 0
    for b = 0, 255 do
        if bad[b] then
            n = n + 1
            assert(codes[n], "Wire.SetUnsafe: too many unsafe bytes")
            escFor[string.char(b)] = string.char(esc) .. codes[n]
            byteFor[codes[n]] = string.char(b)
            local ch = string.char(b)
            parts[#parts + 1] = b == 0 and "%z" or (ch:match("%w") and ch or ("%" .. ch))
        end
    end
    ESC = string.char(esc)
    escClass = "[" .. table.concat(parts) .. "]"
    Wire.unsafe = list
end
Wire.SetUnsafe({ 0 })

function Wire.EncodeEscape(s) return (s:gsub(escClass, escFor)) end

function Wire.DecodeEscape(s)
    if type(s) ~= "string" then return nil end
    local out, i = {}, 1
    while true do
        local j = s:find(ESC, i, true)
        if not j then out[#out + 1] = s:sub(i) break end
        local b = byteFor[s:sub(j + 1, j + 1)]
        if not b then return nil end
        out[#out + 1] = s:sub(i, j - 1)
        out[#out + 1] = b
        i = j + 2
    end
    return table.concat(out)
end

local B64 = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/"
local b64Val = {}
for i = 1, 64 do b64Val[B64:byte(i)] = i - 1 end
local floor = math.floor

function Wire.EncodeB64(s)
    local out = {}
    for i = 1, #s, 3 do
        local a, b, c = s:byte(i, i + 2)
        local n = a * 65536 + (b or 0) * 256 + (c or 0)
        local w = { floor(n / 262144), floor(n / 4096) % 64, floor(n / 64) % 64, n % 64 }
        for k = 1, c and 4 or (b and 3 or 2) do out[#out + 1] = B64:sub(w[k] + 1, w[k] + 1) end
    end
    return table.concat(out)
end

function Wire.DecodeB64(s)
    if type(s) ~= "string" or #s % 4 == 1 then return nil end
    local out = {}
    for i = 1, #s, 4 do
        local n, got = 0, 0
        for k = i, i + 3 do
            local v = 0
            if k <= #s then
                v = b64Val[s:byte(k)]
                if not v then return nil end
                got = got + 1
            end
            n = n * 64 + v
        end
        local a, b, c = floor(n / 65536), floor(n / 256) % 256, n % 256
        if got == 4 then out[#out + 1] = string.char(a, b, c)
        elseif got == 3 then
            if c ~= 0 then return nil end
            out[#out + 1] = string.char(a, b)
        else
            if b ~= 0 or c ~= 0 then return nil end
            out[#out + 1] = string.char(a)
        end
    end
    return table.concat(out)
end

function Wire.Encode(s) if Wire.MODE == "b64" then return Wire.EncodeB64(s) end return Wire.EncodeEscape(s) end
function Wire.Decode(s) if Wire.MODE == "b64" then return Wire.DecodeB64(s) end return Wire.DecodeEscape(s) end

-- Encoded length of n raw bytes in base 64.
local function B64Len(n) return floor(n / 3) * 4 + ({ 0, 2, 3 })[n % 3 + 1] end

function Wire.Split(header, payload, max)
    max, header = max or Wire.MAX_LEN, header or ""
    local room = max - #header
    if room < 4 then return nil, "header too long" end
    local out, b64 = {}, Wire.MODE == "b64"
    local function Emit(enc) out[#out + 1] = header .. enc end
    if type(payload) == "string" then
        if b64 then
            local per = floor(room / 4) * 3
            for i = 1, #payload, per do Emit(Wire.EncodeB64(payload:sub(i, i + per - 1))) end
        else
            local cur, len = {}, 0
            for i = 1, #payload do
                local ch = payload:sub(i, i)
                local e = escFor[ch] or ch
                if len + #e > room then Emit(table.concat(cur)) cur, len = {}, 0 end
                cur[#cur + 1] = e
                len = len + #e
            end
            if len > 0 then Emit(table.concat(cur)) end
        end
        if #out == 0 then Emit("") end
        return out
    end
    -- whole records
    local cur, raw, enc = {}, 0, 0
    local function Flush()
        if #cur > 0 then Emit(b64 and Wire.EncodeB64(table.concat(cur)) or table.concat(cur)) end
        cur, raw, enc = {}, 0, 0
    end
    for _, rec in ipairs(payload) do
        local e = b64 and rec or Wire.EncodeEscape(rec)
        if (b64 and B64Len(#rec) or #e) > room then return nil, "record too long" end
        if (b64 and B64Len(raw + #rec) or enc + #e) > room then Flush() end
        cur[#cur + 1] = e
        raw, enc = raw + #rec, enc + #e
    end
    Flush()
    return out
end

-- A kill, death, sighting or test ping that passed: pinned, said and
-- counted. ally (3.9.0): a live kill or death an ally whispered (Allies
-- Sync): pinned and said like a guildmate's, never the guild's (ng), no
-- haze. liveId: the event's identity; a pin with the same identity
-- already here (the same event heard from both circles) is the one pin.
local function Land(text, channel, sender, liveId, ally)
    local now = GetTime()
    -- The same message arrives twice from a guildmate who is also in your
    -- group (GUILD and PARTY/RAID): keep the first copy.
    local key = sender .. "\031" .. text
    if dupSeen[key] and now - dupSeen[key] < 10 then diag.dup = diag.dup + 1 return end
    dupSeen[key] = now

    local sep = text:find(";", 1, true) and ";" or "|" -- 3.3.0 used "|"
    local ver, kind, mapID, x, y, f1, f2, f3, f4, f5, f6, f7, f8, f9, f10 = strsplit(sep, text)
    -- Flood guard for sightings only: at most 6 per sender per 10 seconds.
    -- Kills, deaths and test pings always get through (the sender already
    -- limits them). Until 3.6.1 a 3-second limit on every message dropped
    -- kills that came right after a sighting, which in a fight is most of them.
    if kind == "S" then
        local b = senderSeen[sender]
        if not b or now - b.t >= 10 then b = { t = now, n = 0 } senderSeen[sender] = b end
        if b.n >= 6 then return end
        b.n = b.n + 1
    end
    if now - lastSweep > 60 then
        lastSweep = now
        for k, t in pairs(dupSeen) do if now - t >= 10 then dupSeen[k] = nil end end
        for k, b in pairs(senderSeen) do if now - b.t >= 10 then senderSeen[k] = nil end end
    end
    mapID, x, y = tonumber(mapID), tonumber(x), tonumber(y)
    if ver ~= C.PROTO or (kind ~= "S" and kind ~= "D" and kind ~= "K" and kind ~= "T") then diag.bad = diag.bad + 1 return end
    if not mapID or not x or not y or x < 0 or x > 1 or y < 0 or y > 1 then diag.bad = diag.bad + 1 return end
    if not C_Map.GetMapInfo(mapID) then diag.bad = diag.bad + 1 return end
    shareStats.got = shareStats.got + 1
    if kind == "S" then -- a sighting in a neutral town you've walked through
        local z = db.maps[mapID]
        if z and z.town and z.town[Cell(x, y, C.SW, C.SH)] then return end
    end
    local from = Ambiguate(sender, "short")

    if kind == "T" then -- a test ping: always announced, shown for two minutes
        shared[#shared + 1] = { kind = "S", mapID = mapID, x = x, y = y, t = time(), from = from, expire = time() + 120 }
        S.dirty = true
        Print(("test ping from %s in %s received. Sharing works."):format(from, MapName(mapID)))
        return
    end

    -- 3.9.0: one event, one pin, whichever circle brought it first
    if liveId and (kind == "K" or kind == "D") then
        local z = db.maps[mapID]
        for _, g in ipairs(z and z.gmarks or {}) do
            if g.id == liveId then diag.dup = diag.dup + 1 return end
        end
    end
    local full = FullSender(sender)
    local zone = MapName(mapID)
    local say = cfg.guildChat ~= false
    local said, kill
    if kind == "K" then said, kill = NoteKill(f9, mapID, x, y, full, from) end
    if said then
        -- someone already said this kill: their haze only, no pin, no line
        diag.folded = diag.folded + 1
        if not ally then ns.AddHeat(ns.GuildLayer(mapID, "guildBattle", full), Cell(x, y, C.SW, C.SH), 1) end
        S.dirty = true
        return
    end
    if kind == "S" then
        if #shared >= 200 then table.remove(shared, 1) end
        shared[#shared + 1] = { kind = kind, mapID = mapID, x = x, y = y, t = time(), from = from,
            expire = time() + C.SIGHT_LIVE, al = ally or nil } -- 3.9.0: an ally's, shown with allies on
    else
        -- Kills and deaths are saved (3.7.4), so they can fade over 3 days
        -- instead of vanishing at logout. 300 per zone, oldest dropped.
        local z = ns.ZoneData(mapID)
        z.gmarks = z.gmarks or {}
        local g = { kind = kind, x = x, y = y, t = time(), from = from, full = full, id = liveId }
        -- guild sync: from a group member who isn't on the guild roster (or
        -- before the roster loaded): pinned, never filed as the guild's
        if ally then g.ng, g.al = true, true -- an ally's (3.9.0): never the guild's
        elseif not Roster.FromGuild(channel, sender) then g.ng = true diag.notGuild = (diag.notGuild or 0) + 1
        else g.gc = ns.Log and ns.Log.GuildId and ns.Log.GuildId() or nil end -- 3.9.0: whose guild it was
        -- 3.8.5: the victim's name and class on a kill pin, for the Ledger.
        -- A sender before 3.8.5 sends no class; before 3.7, no name.
        if kind == "K" then
            if f9 and f9 ~= "" then g.vn = f9 end
            -- 3.10: they killed your killer: a mug (Mugs.lua)
            if f9 and f9 ~= "" and ns.Mugs then pcall(ns.Mugs.TheyKilled, sender, f9) end
            if ns.Grudge then ns.Grudge.PaidBy(full, f9) end
            if f10 and VICTIM_CLASS[f10] then g.vc = f10 end
        end
        z.gmarks[#z.gmarks + 1] = g
        if kill then kill.pin = z.gmarks[#z.gmarks] end
        while #z.gmarks > C.GMARK_CAP do table.remove(z.gmarks, 1) end
    end
    S.dirty = true
    -- A guildmate's kills and deaths go into their own layer of the haze
    -- (3.7), never into yours; deaths also into their dangerous ground.
    local c = Cell(x, y, C.SW, C.SH)
    if (kind == "K" or kind == "D") and not ally then
        ns.AddHeat(ns.GuildLayer(mapID, "guildBattle", full), c, 1)
        if kind == "D" then ns.AddHeat(ns.GuildLayer(mapID, "guildDeaths", full), c, 1) end
    end
    if kind == "K" or kind == "D" then
        if ns.Ground then ns.Ground.Forget(mapID) end
    end
    -- Kills and deaths get one chat line wherever they happen, unless that's
    -- turned off (3.8.3); sightings are map-only. A 3.7 sender's line carries
    -- the tier and feat.
    if kind == "K" then
        -- printed by NoteKill's timer, with anyone else who has credit
        if say then kill.line = ns.Feats.GuildKillLine(from, zone, f1, f2, f3, f4, f5, f6, f7, f8, f9) end
    elseif kind == "D" then
        if f1 and f1 ~= "" then ns.Feats.GuildDeath(f1, from) end
        if say then Print(ns.Feats.GuildDeathLine(from, zone, f1, f2, f3, f4 or "")) end
    end
    if kind ~= "S" then
        shareStats.lastEvent = ("%s %s in %s, %s"):format(from, kind == "K" and "kill" or "death", zone, date("%H:%M"))
    end
end


-- 3.7.8: guildmates' messages are received everywhere, battlegrounds,
-- arenas, dungeons and raids included, so you hear about their open-world
-- kills and deaths while you're inside and their pins are waiting on your
-- map when you come out. Inside, Warpath still sends nothing and records
-- nothing of yours.
-- replay: a whisper held until the roster loaded, already counted once.
function Receive(prefix, text, channel, sender, replay)
    local inside = S.inInstance
    if not replay then
        diag.all = diag.all + 1
        if inside then diag.allInside = diag.allInside + 1 end
        if Lockdown() then diag.lockdownSeen = diag.lockdownSeen + 1 end
    end
    if Secret(prefix) then diag.secretPrefix = diag.secretPrefix + 1 return end
    if inside and not replay and type(channel) == "string" and not Secret(channel) then
        diag.channels[channel] = (diag.channels[channel] or 0) + 1
    end
    if prefix ~= C.COMM then return end
    if not replay then
        diag.ours = diag.ours + 1
        if inside then diag.oursInside = diag.oursInside + 1 end
    end
    -- 3.9.0: allies' handshake (J) and envelope (W), whispers only: no
    -- roster gate (an ally is anyone); Allies.lua checks the sender itself
    if type(text) == "string" and not Secret(text) and (text:sub(1, 4) == C.PROTO .. "|J|" or text:sub(1, 4) == C.PROTO .. "|W|") then
        if channel == "WHISPER" and type(sender) == "string" and not Secret(sender) and ns.Allies then
            ns.Allies.OnMessage(text, FullSender(sender))
        end
        return
    end
    -- 3.9.0: a campaign asked for and sent (CampShare.lua), whispers only:
    -- no roster gate (an ally or a stranger nearby may ask); CampShare checks
    -- each request against who the campaign was shared with
    if type(text) == "string" and not Secret(text) and text:sub(1, 4) == C.PROTO .. "|C|" then
        if channel == "WHISPER" and type(sender) == "string" and not Secret(sender) and ns.CampShare then
            ns.CampShare.OnMessage(text, FullSender(sender))
        end
        return
    end
    -- 3.10: a raised mug or a note that offers one (Mugs.lua): whispers,
    -- your group and your guild; no roster gate (a party member outside the
    -- guild may raise one), Mugs.lua takes it only from a companion
    if type(text) == "string" and not Secret(text) and text:sub(1, 4) == C.PROTO .. "|M|" then
        if type(sender) == "string" and not Secret(sender) and not Secret(channel) and ns.Mugs then
            ns.Mugs.OnMessage(text:sub(3), FullSender(sender), channel)
        end
        return
    end
    if not cfg.share then diag.off = diag.off + 1 return end
    if Secret(text) or Secret(sender) or Secret(channel) or type(text) ~= "string" or type(sender) ~= "string" then
        diag.unreadable = diag.unreadable + 1
        if inside then diag.unreadableInside = diag.unreadableInside + 1 end
        return
    end
    -- guild sync: a whisper only from someone on the guild roster
    local verdict = Roster.Accept(channel, sender)
    if verdict == "hold" then Hold(prefix, text, channel, sender) return end
    if verdict == "drop" then Roster.Dropped(sender) return end
    local head = text:sub(1, 4)
    local isMe = sender == myFull or Ambiguate(sender, "short") == myName or ns.IsMe(sender) or ns.IsEcho(text, sender)
    -- phase 0's tests (Sync.lua): your own guild echo is their answer
    if head == C.PROTO .. "|P|" then
        if ns.Probe then ns.Probe.OnMessage(text, FullSender(sender), channel, isMe) end
        return
    end
    if isMe then
        diag.own = diag.own + 1
        return
    end
    -- 3.9.0: dungeon records (DgShare.lua), on GUILD or whispered back
    if head == C.PROTO .. "|U|" then
        if ns.DgShare then ns.DgShare.OnMessage(text, FullSender(sender), channel) end
        return
    end
    -- battle-haze sync (3.7): hellos and history
    if head == C.PROTO .. "|H|" or head == C.PROTO .. "|B|" then
        if ns.Sync then ns.Sync.OnMessage(text, FullSender(sender), channel) end
        return
    end
    -- guild sync: the war log's exchange (Exchange.lua), whispers only
    local Ex = ns.Exchange
    if Ex and text:sub(1, 2) == C.PROTO .. "|" and Ex.KINDS[text:sub(3, 3)] and text:sub(4, 4) == "|" then
        Ex.OnMessage(text, FullSender(sender), channel)
        return
    end
    -- guild sync: a live kill or death with its identity goes in the war
    -- log first (before the duplicate check, so a copy that came on PARTY
    -- first doesn't keep the GUILD one out); liveId stamps its pin
    local liveId
    if Ex and (head == C.PROTO .. "|K|" or head == C.PROTO .. "|D|") then
        liveId = Ex.FileLive({ strsplit("|", text) }, text:sub(3, 3), channel, FullSender(sender))
    end
    Land(text, channel, sender, liveId)
end

-- An ally's live kill, death or (3.9.0) sighting (AlliesSync.lua): text is
-- the guild's K, D or S message as they'd send it, already checked; liveId as above.
ns.LandAlly = function(text, sender, liveId) return Land(text, "WHISPER", sender, liveId, true) end

-- Errors are counted, not raised, so a bad message can't stop the next one.
local function OnComm(...)
    local ok, err = pcall(Receive, ...)
    if not ok then
        diag.errors = diag.errors + 1
        diag.lastError = Secret(err) and "(unreadable)" or tostring(err)
    end
end

local function DiagStatus()
    local d = diag
    Print(("diagnostics: %d Warpath messages reached your client (%d inside an instance), %d unreadable (%d inside), %d errors."):format(
        d.ours, d.oursInside, d.unreadable, d.unreadableInside, d.errors))
    Print(("dropped: %d your own echo, %d duplicates, %d repeat kills of one enemy, %d malformed%s."):format(
        d.own, d.dup, d.folded, d.bad, d.off > 0 and (", " .. d.off .. " while sharing was off") or ""))
    local parts = {}
    for ch, n in pairs(d.channels) do parts[#parts + 1] = ch .. " " .. n end
    table.sort(parts)
    local lock = Lockdown()
    Print(("inside instances: %d addon messages from all addons%s, %d with an unreadable prefix. Chat lockdown now: %s (on for %d arrivals)."):format(
        d.allInside, #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or "", d.secretPrefix,
        lock == nil and "unknown" or (lock and "on" or "off"), d.lockdownSeen))
    if d.lastError then Print("last error: " .. d.lastError) end
end

-- guild sync: the send queue and who's allowed to whisper, for /warpath share status.
local function WireStatus()
    local live, normal, bulk, to = Wire.Counts()
    local st, parts = Wire.stats, {}
    for why, n in pairs(st.why) do parts[#parts + 1] = n .. " " .. why end
    table.sort(parts)
    local codes = {}
    for code, n in pairs(st.codes) do codes[#codes + 1] = "code " .. code .. " x" .. n end
    table.sort(codes)
    Print(("send queue: %d waiting (%d kills and deaths, %d other, %d history for %d guildmate%s) | %d refused by the game and tried again%s | %d dropped%s."):format(
        live + normal + bulk, live, normal, bulk, to, to == 1 and "" or "s", st.refused,
        #codes > 0 and (" (" .. table.concat(codes, ", ") .. ")") or "", st.dropped,
        #parts > 0 and (" (" .. table.concat(parts, ", ") .. ")") or ""))
    local r = Roster.stats
    Print(("guild roster %s | whispers dropped from outside the guild: %d%s | %d waited for the roster, %d waiting now | %d kills and deaths from group members outside the guild (pinned, not the guild's)."):format(
        Roster.loaded and "loaded" or "not loaded yet", r.dropped, r.last and (" (last: " .. r.last .. ")") or "",
        r.held, Roster.Held(), diag.notGuild or 0))
end

-- Shared with the other files.
ns.DiagStatus = DiagStatus
ns.WireStatus = WireStatus
ns.Lockdown = Lockdown
ns.DiagCount = function(key) return diag[key] or 0 end
ns.NoteKill = NoteKill
ns.FlushShare = FlushShare
ns.OnComm = OnComm
ns.Share = Share
ns.shareStats = shareStats
ns.Wire = Wire
ns.Roster = Roster
-- Is this pin the guild's you're in now? Not from a group member outside
-- it (g.ng); from 3.9.0 stamped with the guild it came in (g.gc), and one
-- from before, unstamped, only when its sender is on today's roster: 3.8.6
-- counted an old guild's pins as the new one's. The map draws every pin,
-- whatever this says, until it fades. onRoster: a set of roster names
-- (Roster.Key) to judge by, in place of the client's roster.
ns.FromGuild = function(g, onRoster)
    if type(g) ~= "table" or g.ng then return false end
    if g.gc then return g.gc == (ns.Log and ns.Log.GuildId and ns.Log.GuildId()) end
    if onRoster then return onRoster[NameKey(g.full or g.from)] == true or onRoster[NameKey(g.from)] == true end
    return Roster.Known(g.full or g.from) == true
end
