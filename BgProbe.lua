-- Warpath: BgProbe (3.9 battleground mode, phase 0; never shipped in a release)
-- Inside a battleground it records by itself what the client lets an addon
-- read there, out of combat and in a fight: the scoreboard, the winner, the
-- battleground's messages, map landmarks, your own casts and buffs, where you
-- stand, die and release, reputation around the match, and the map's art.
-- probe3 adds the limits 3.9 has to design around: what survives a reload,
-- a late join, leaving early or going straight into the next match; taint
-- and cost; the score over time; every scoreboard row; and the people
-- around you (raid, guild roster, friends list, addon messages by channel).
-- The questions are section 4 of docs/design/battlegrounds-data.md; what Joe
-- does with this build is docs/design/battlegrounds-probe.md.
--
-- Rules: every read goes through pcall, and nothing hidden (a "secret value")
-- is ever compared, printed or joined; it is written down as hidden. The
-- probe only watches: its own frame, its own timers, and one saved key,
-- WarpathGlobal.bgProbe, which Warpath ignores. Nothing else is touched.
-- The one thing it sends is a test whisper to yourself, under its own
-- prefix (WPPROBE), so no other copy of Warpath ever sees it.
local ADDON, ns = ...

-- Test builds only (3.9.0): a release build ("3.9.0", no "-") loads none of this.
if not (type(ns.VERSION) == "string" and ns.VERSION:find("-", 1, true)) then return end

local Secret = ns.Secret
local VERSION_TAG = "bgprobe1"      -- the store's shape; later probes keep probe1's log
local BUILD = "probe3"
local MAX_LINES = 800               -- the general log (outside matches), oldest dropped first
local MATCH_LINES = 2500            -- one match's own log (probe3: kept with the match)
local KEEP_LOGS = 6                 -- matches that keep their log; older ones keep their summary
-- lines per match, per kind; the match's end has none, nor do deaths
local LIMIT = {
    msg = 250, poi = 250, cast = 150, take = 150, aura = 40, sb = 40, zone = 150, rep = 40, loot = 30,
    misc = 80, flag = 60, score = 400, honor = 200, addon = 60, target = 20, taint = 50, queue = 40, people = 20,
}
local NOLIMIT = { death = true, ["end"] = true }
-- The eight battleground factions (section 6): WSG, AB, Darkspear, AV.
local FACTIONS = { 890, 889, 509, 510, 2799, 2798, 730, 729 }
local BG_MAPS = { 1459, 1460, 1461 }
local FLAG_BUFFS = { [23333] = true, [23335] = true } -- Horde Flag, Alliance Flag (vanilla IDs)
-- Opening: the flag click. probe2 found it counts as a known spell, so it
-- fell under "spellbook spells twice a match"; now it's logged every time.
local ALWAYS_CAST = { [21651] = true }
local MARKS = { 20558, 20559, 20560, 274895 } -- Marks of Honor: Warsong, Arathi, Alterac, Darkspear
local DESERTER = 26013
local PROBE_PREFIX = "WPPROBE"
-- The scoreboard's team: 0 Horde, 1 Alliance (probe2). A race's own side,
-- to spot a mixed-faction team.
local RACE_SIDE = {
    Orc = 0, Undead = 0, Scourge = 0, Tauren = 0, Troll = 0, ["Blood Elf"] = 0, Goblin = 0,
    Human = 1, Dwarf = 1, ["Night Elf"] = 1, Gnome = 1, Draenei = 1, Worgen = 1, ["High Elf"] = 1,
}

local P = {}
ns.BgProbe = P
local store, cur
-- When you last left a match, this session only. probe2 saved it, but
-- GetTime() starts again after a restart, so every reputation gain since
-- looked like "just after a match" and flooded the log.
local lastLeave

---------------------------------------------------------------------------
-- Reading without ever touching a hidden value
---------------------------------------------------------------------------

local function Safe(fn, ...)
    if type(fn) ~= "function" then return nil end
    return ns.Foes.Safe(fn, ...)
end

local function pack(...) return { n = select("#", ...), ... } end

-- Any hidden value in v, a table's keys and fields included (two deep).
local function HasSecret(v, depth)
    if Secret(v) then return true end
    if type(v) ~= "table" or (depth or 0) >= 2 then return false end
    for k, x in pairs(v) do
        if Secret(k) or HasSecret(x, (depth or 0) + 1) then return true end
    end
    return false
end

-- A short, printable picture of a value. Hidden values come out as SEC.
local function Desc(v, depth)
    if Secret(v) then return "SEC" end
    local t = type(v)
    if t == "string" then return '"' .. v:gsub("|", "||"):sub(1, 80) .. '"' end
    if t ~= "table" then return tostring(v) end
    depth = depth or 0
    if depth >= 2 then return "{..}" end
    local parts, n = {}, 0
    for k, x in pairs(v) do
        n = n + 1
        if n > 24 then parts[#parts + 1] = "..." break end
        local key = Secret(k) and "SEC" or tostring(k)
        parts[#parts + 1] = key .. "=" .. Desc(x, depth + 1)
    end
    return "{" .. table.concat(parts, " ") .. "}"
end

local function D(v)
    local ok, s = pcall(Desc, v)
    s = ok and s or "ERR(desc)"
    if #s > 300 then s = s:sub(1, 297) .. "..." end
    return s
end

local function DescAll(r, from)
    local parts = {}
    for i = from or 2, r.n do parts[#parts + 1] = D(r[i]) end
    return table.concat(parts, ", ")
end

-- yes / no / hidden / part (some fields hidden) for returned values r[from..n].
local function StatusOf(r, from)
    local sec, any, part = 0, false, false
    for i = from or 2, r.n do
        local v = r[i]
        if Secret(v) then sec = sec + 1
        elseif v ~= nil and v ~= false then
            if type(v) == "table" then
                if next(v) ~= nil then any = true end
                if HasSecret(v) then part = true end
            elseif v ~= "" then any = true end
        end
    end
    if sec > 0 and not any then return "hidden" end
    if sec > 0 or part then return "part" end
    return any and "yes" or "no"
end

-- Call fn through pcall. Returns status, the packed results (r[2..n]) and
-- a description of them.
local function Call(fn, ...)
    if type(fn) ~= "function" then return "missing", { n = 1 }, "missing" end
    local r = pack(pcall(fn, ...))
    if not r[1] then
        local err = Secret(r[2]) and "SEC" or tostring(r[2])
        return "error", { n = 1 }, "ERROR " .. err:sub(1, 120)
    end
    local ok, st = pcall(StatusOf, r, 2)
    return ok and st or "error", r, DescAll(r, 2)
end

local function Get(tbl, name)
    return type(tbl) == "table" and tbl[name] or nil
end

-- A position (a Vector2D, or anything with x and y) as "0.123,0.456".
local function XY(v)
    if type(v) ~= "table" or Secret(v) then return nil end
    local x, y = Get(v, "x"), Get(v, "y")
    if (x == nil or y == nil) and type(v.GetXY) == "function" then
        local ok, a, b = pcall(v.GetXY, v)
        if ok then x, y = a, b end
    end
    if Secret(x) or Secret(y) then return "SEC" end
    if type(x) ~= "number" or type(y) ~= "number" then return nil end
    return ("%.3f,%.3f"):format(x, y)
end

---------------------------------------------------------------------------
-- The log
---------------------------------------------------------------------------

local function Ctx()
    local c = Safe(UnitAffectingCombat, "player")
    if c == true then return "fight" end
    if c == false then return "out" end
    return "unk"
end

local function Now() return GetTime() end

local function Store()
    if not store then
        WarpathGlobal = WarpathGlobal or {}
        local g = WarpathGlobal
        if type(g.bgProbe) ~= "table" or g.bgProbe.v ~= VERSION_TAG then
            g.bgProbe = { v = VERSION_TAG, lines = {}, checks = {}, matches = {}, art = {} }
        end
        store = g.bgProbe
        store.lastLeave = nil -- probe2's, from another session (see lastLeave)
    end
    return store
end

-- The log a line goes to: the match's own while one is on, else the general one.
local function Line(kind, fmt, ...)
    local s = Store()
    if cur and kind then
        cur.n[kind] = (cur.n[kind] or 0) + 1
        if not cur.ending and not NOLIMIT[kind] and cur.n[kind] > (LIMIT[kind] or 40) then
            cur.dropped = (cur.dropped or 0) + 1
            cur.drops[kind] = (cur.drops[kind] or 0) + 1
            return
        end
    end
    local ok, text = pcall(string.format, fmt, ...)
    if not ok then text = fmt end
    local clock = date("%H:%M:%S")
    local at = cur and ("+%d"):format(math.floor(Now() - cur.t0)) or "-"
    local lines, cap = s.lines, MAX_LINES
    if cur then lines, cap = cur.match.lines, MATCH_LINES end
    lines[#lines + 1] = ("%s %s %s %s"):format(clock, at, Ctx(), text)
    while #lines > cap do table.remove(lines, 1) end
end

-- One check's tally: how often it read yes / no / hidden / ... in each context,
-- with the first readable example kept.
local function Mark(key, status, example, ctx)
    local s = Store()
    ctx = ctx or Ctx()
    local c = s.checks[key]
    if not c then c = {} s.checks[key] = c end
    local t = c[ctx]
    if not t then t = {} c[ctx] = t end
    t[status] = (t[status] or 0) + 1
    if example and (status == "yes" or status == "part") and not c.ex then
        c.ex = example:sub(1, 160)
    end
end

-- Call, tally and (optionally) log in one go.
local function Probe(key, kind, label, fn, ...)
    local st, r, text = Call(fn, ...)
    Mark(key, st, text)
    if kind then Line(kind, "%s %s: %s", label or key, st, text) end
    return st, r
end

-- A plain string, or nil when hidden or not a string.
local function Str(v)
    if Secret(v) or type(v) ~= "string" then return nil end
    return v
end

-- Name shape, never the name compared when hidden: "First Last", "Name-Realm", "Name".
local function Shape(name)
    if Secret(name) then return "hidden" end
    if type(name) ~= "string" or name == "" then return "none" end
    if name:find("%-") then return "Name-Realm" end
    if name:find(" ") then return "First Last" end
    return "Name"
end

local function Bare(name)
    name = Str(name)
    return name and (name:gsub("%-.*$", "")) or nil
end

-- Your name as others see it: "First Last" on Forever. UnitName gives only
-- "First" and the realm reads as empty, so a whisper to ns.myName goes to
-- nobody ("No player named Lethality", probe3's first install). Learned
-- from your own scoreboard row, or UnitFullName's second part, or the one
-- guild roster entry whose first word is yours; kept once learned. nil if
-- none of them says: then nothing is sent.
local function Learn(name)
    name = Str(name)
    local first = Str(ns.myName)
    if not (name and first) then return nil end
    name = name:gsub("%-.*$", "")
    local a = name:match("^(%S+) %S")
    if not a or a:lower() ~= first:lower() then return nil end
    local s = store or WarpathGlobal and WarpathGlobal.bgProbe
    if s and s.myFull ~= name then
        s.myFull = name
        if Line then pcall(Line, "people", "ME learned %s", name) end
    end
    return name
end

local function FullName()
    local s = store
    if s and Str(s.myFull) then return s.myFull end
    local ok, a, b = pcall(UnitFullName, "player")
    if ok and Str(a) and Str(b) and b ~= "" then
        local n = Learn(a .. " " .. b)
        if n then return n end
    end
    local first = Str(ns.myName)
    local num = Safe(GetNumGuildMembers)
    if first and type(num) == "number" then
        local found
        for i = 1, math.min(num, 1000) do
            local name = Str(Safe(GetGuildRosterInfo, i))
            local w = name and name:match("^(%S+) %S")
            if w and w:lower() == first:lower() then
                if found then return nil end -- two of them: can't tell
                found = name
            end
        end
        if found then return Learn(found) end
    end
    return nil
end

---------------------------------------------------------------------------
-- What is read
---------------------------------------------------------------------------

local function MapID()
    return Safe(C_Map and C_Map.GetBestMapForUnit, "player")
end

local function ServerTime() return Safe(GetServerTime) end

local function RunTime() return Safe(GetBattlefieldInstanceRunTime) end

-- Map, position, subzone, minimap zone. Logs a line when asked; the 5-second
-- tick only tallies (probe2's tick lines used up the position limit, and
-- three of five deaths went unlogged).
local function Where(tag, log)
    local ctx = Ctx()
    local m = MapID()
    Mark("mapid", m and "yes" or "no", m and tostring(m), ctx)
    local pst, x, y = "no", nil, nil
    if m and C_Map and C_Map.GetPlayerMapPosition then
        local ok, pos = pcall(C_Map.GetPlayerMapPosition, m, "player")
        if not ok then pst = "error"
        elseif Secret(pos) then pst = "hidden"
        elseif pos then
            local ok2, a, b = pcall(pos.GetXY, pos)
            if not ok2 then pst = "error"
            elseif Secret(a) or Secret(b) then pst = "hidden"
            elseif a and (a ~= 0 or b ~= 0) then pst, x, y = "yes", a, b end
        end
    elseif not (C_Map and C_Map.GetPlayerMapPosition) then pst = "missing" end
    Mark("pos", pst, x and ("%.3f %.3f"):format(x, y), ctx)
    -- probe3: the world position, the other way in (restricted in instances on retail)
    local ust, _, utext = Call(UnitPosition, "player")
    Mark("upos", ust, utext, ctx)
    local sst, sr, sub = Call(GetSubZoneText)
    Mark("subzone", sst, sub, ctx)
    local mst, _, mini = Call(GetMinimapZoneText)
    Mark("minizone", mst, mini, ctx)
    if cur and tag == "tick" then
        -- seconds in each subzone, in and out of a fight
        local name = Secret(sr[2]) and "SEC" or (Str(sr[2]) or "?")
        if name == "" then name = "(between)" end
        local key = name .. "/" .. ctx
        cur.zone[key] = (cur.zone[key] or 0) + 5
        local hst = Call(UnitHealth, "player")
        Mark("health", hst, nil, ctx)
        local lst, lr = Call(C_ChatInfo and C_ChatInfo.InChatMessagingLockdown)
        local lv = lr[2]
        Mark("lockdown", lst == "missing" and "missing" or Secret(lv) and "hidden" or (lv == true and "yes" or "no"), nil, ctx)
        if ctx == "fight" then
            local pl = Safe(C_NamePlate and C_NamePlate.GetNamePlates)
            if type(pl) == "table" then
                Mark("plates", "yes", tostring(#pl), ctx)
                if #pl > (cur.platesMax or 0) then cur.platesMax = #pl end
                local enemy, hidden = 0, 0
                for i = 1, math.min(#pl, 30) do
                    local unit = Get(pl[i], "namePlateUnitToken")
                    if type(unit) == "string" then
                        local okE, ev = pcall(UnitIsEnemy, "player", unit)
                        if okE and Secret(ev) then hidden = hidden + 1 elseif okE and ev == true then enemy = enemy + 1 end
                    end
                end
                if #pl > 0 then Mark("plateenemy", hidden > 0 and (enemy > 0 and "part" or "hidden") or "yes", tostring(enemy), ctx) end
                if enemy > (cur.enemyMax or 0) then cur.enemyMax = enemy end
            else
                Mark("plates", pl == nil and "no" or "hidden", nil, ctx)
            end
        end
    end
    local text = ("map=%s pos=%s sub=%s mini=%s"):format(tostring(m),
        x and ("%.3f,%.3f"):format(x, y) or pst, sub, mini)
    if log then
        local kind = (tag == "death" or tag == "alive" or tag == "unghost") and "death" or "zone"
        Line(kind, "WHERE %s %s", tag, text)
    end
    return text, Str(sr[2])
end

local function Battlegrounds()
    local n = Safe(GetNumBattlegroundTypes)
    Mark("bglist", type(n) == "number" and n > 0 and "yes" or (n == nil and "hidden" or "no"), tostring(n))
    Line("misc", "BGLIST count=%s", tostring(n))
    if type(n) ~= "number" then return end
    for i = 1, math.min(n, 12) do
        local st, _, text = Call(GetBattlegroundInfo, i)
        if st == "missing" then
            -- probe2: GetBattlegroundInfo is missing on Forever; other names it may go by
            local st2, _, t2 = Call(C_PvP and C_PvP.GetBattlegroundInfo, i)
            text = "GetBattlegroundInfo missing; C_PvP.GetBattlegroundInfo " .. st2 .. ": " .. t2
        end
        Line("misc", "BG %d %s", i, text)
    end
    local _, _, rnd = Call(C_PvP and C_PvP.GetRandomBGInfo)
    Line("misc", "BG random: %s", rnd)
end

local function Reputation(tag)
    local any = false
    for _, id in ipairs(FACTIONS) do
        local st, r, text = Call(C_Reputation and C_Reputation.GetFactionDataByID, id)
        if st == "missing" then st, r, text = Call(GetFactionInfoByID, id) end
        if st ~= "no" then any = true end
        local d = r[2]
        if type(d) == "table" and not Secret(d) then
            local f = {}
            for _, k in ipairs({ "name", "reaction", "currentStanding", "currentReactionThreshold", "nextReactionThreshold" }) do
                f[#f + 1] = D(d[k])
            end
            text = table.concat(f, " ")
        end
        Mark("rep", st, text)
        Line("rep", "REP %s %d %s: %s", tag, id, st, text)
    end
    return any
end

-- Marks of Honor in your bags: a second word on win or loss, and the reward.
local function Marks(tag)
    local parts, st = {}, "no"
    for _, id in ipairs(MARKS) do
        local s2, _, t = Call((C_Item and C_Item.GetItemCount) or GetItemCount, id)
        if s2 ~= "no" then st = s2 end
        parts[#parts + 1] = id .. "=" .. t
    end
    Mark("marks", st, table.concat(parts, " "))
    Line("loot", "MARKS %s %s", tag, table.concat(parts, " "))
end

local function Art(m)
    local st, r, text = Call(C_Map and C_Map.GetMapArtLayerTextures, m, 1)
    local tiles = r[2]
    local n = type(tiles) == "table" and not Secret(tiles) and #tiles or 0
    local _, _, layers = Call(C_Map and C_Map.GetMapArtLayers, m)
    Mark("art", n > 0 and "yes" or st == "yes" and "no" or st, ("%d: %d tiles"):format(m, n))
    Line("misc", "ART map=%s %s tiles=%d first=%s layers=%s", tostring(m), st, n,
        n > 0 and D(tiles[1]) or "-", layers)
    Store().art["map" .. tostring(m)] = { n = n, first = n > 0 and D(tiles[1]) or nil }
end

local function MyGUID() return Safe(UnitGUID, "player") end

---------------------------------------------------------------------------
-- People: raid, guild roster, friends list (any circle, not just the guild)
---------------------------------------------------------------------------

-- Names as the guild roster spells them, bare (no realm); how many; the status.
local function RosterNames()
    local t, n = {}, 0
    local st, r = Call(GetNumGuildMembers)
    local num = r[2]
    if Secret(num) then return t, 0, "hidden" end
    if type(num) ~= "number" then return t, 0, st end
    local shape
    for i = 1, math.min(num, 1000) do
        local _, rr = Call(GetGuildRosterInfo, i)
        local name = rr[2]
        shape = shape or Shape(name)
        local b = Bare(name)
        if b then t[b] = true n = n + 1 end
    end
    return t, n, num > 0 and (n > 0 and "yes" or "hidden") or "no", shape
end

-- The game's friends list: names, how many, how many online, the status.
local function FriendNames()
    local t, n, online = {}, 0, 0
    local FL = C_FriendList
    local num = Safe(FL and FL.GetNumFriends) or Safe(GetNumFriends)
    if (FL and FL.GetNumFriends or GetNumFriends) == nil then return t, 0, 0, "missing" end
    if type(num) ~= "number" then return t, 0, 0, "hidden" end
    local shape
    for i = 1, math.min(num, 200) do
        local name, on
        if FL and FL.GetFriendInfoByIndex then
            local _, r = Call(FL.GetFriendInfoByIndex, i)
            local info = r[2]
            if type(info) == "table" and not Secret(info) then name, on = info.name, info.connected end
        else
            local _, r = Call(GetFriendInfo, i)
            name, on = r[2], r[6]
        end
        shape = shape or Shape(name)
        local b = Bare(name)
        if b then t[b] = true n = n + 1 end
        if on == true then online = online + 1 end
    end
    return t, n, online, num > 0 and (n > 0 and "yes" or "hidden") or "no", shape
end

-- Your raid in the match: how many, how many names read.
local function RaidNames()
    local num = Safe(GetNumGroupMembers)
    local inst = Safe(IsInGroup, LE_PARTY_CATEGORY_INSTANCE or 2)
    if type(num) ~= "number" then return {}, 0, 0, "hidden", nil, inst end
    local t, n, shape = {}, 0, nil
    for i = 1, math.min(num, 40) do
        local _, r = Call(GetRaidRosterInfo, i)
        shape = shape or Shape(r[2])
        local b = Bare(r[2])
        if b then t[b] = true n = n + 1 end
    end
    return t, num, n, num > 0 and (n > 0 and (n < num and "part" or "yes") or "hidden") or "no", shape, inst
end

local function People(tag)
    local _, gn, gst, gshape = RosterNames()
    Mark("roster", gst, tostring(gn))
    local _, fn, fon, fst, fshape = FriendNames()
    Mark("friends", fst, tostring(fn))
    local _, rnum, rn, rst, rshape, inst = RaidNames()
    Mark("raid", rst, ("%d of %d"):format(rn, rnum))
    Line("people", "PEOPLE %s guild=%s(%d, %s) friends=%s(%d, %d online, %s) raid=%s(%d of %d, %s) instanceGroup=%s me=%s(%s)",
        tag, gst, gn, tostring(gshape), fst, fn, fon, tostring(fshape), rst, rn, rnum, tostring(rshape),
        D(inst), D(ns.myName), Shape(ns.myName))
end

---------------------------------------------------------------------------
-- The scoreboard
---------------------------------------------------------------------------

-- The figures 3.9 would keep, written out in full (a whole row's text is cut
-- at 300 characters, which hid them in probe1).
local FIGURES = { "name", "faction", "killingBlows", "deaths", "honorableKills", "damageDone",
    "healingDone", "honorGained" }
local function Figures(row)
    if type(row) ~= "table" or Secret(row) then return D(row) end
    local parts = {}
    for _, k in ipairs(FIGURES) do parts[#parts + 1] = k .. "=" .. D(row[k]) end
    local stats = row.stats
    if type(stats) == "table" and not Secret(stats) then
        local sp = {}
        for i, x in ipairs(stats) do
            if i > 8 then break end
            sp[#sp + 1] = D(Get(x, "pvpStatID")) .. ":" .. D(Get(x, "pvpStatValue"))
        end
        parts[#parts + 1] = "stats=[" .. table.concat(sp, " ") .. "]"
    else
        parts[#parts + 1] = "stats=" .. D(stats)
    end
    return table.concat(parts, " ")
end

-- Your row and one other. label: "LEAVE" for the read as you leave the
-- instance (does a quick Leave still find the scoreboard?).
local function Rows(final, label)
    local ctx = Ctx()
    local tag = label or (final and "END" or "MID")
    local sfx = label and "Leave" or (final and "End" or "") -- tallied apart, with their own example
    local n = Safe(GetNumBattlefieldScores)
    Mark("sbrows" .. sfx, type(n) == "number" and n > 0 and "yes" or (n == nil and "hidden" or "no"), tostring(n), ctx)
    local own = cur and cur.ownLogged or {}
    local guid = MyGUID()
    local st, r, text = Call(C_PvP and C_PvP.GetScoreInfoByPlayerGuid, guid)
    Mark("sbown" .. sfx, st, text, ctx)
    local key = tag .. ctx
    local full = final or not own[key]
    own[key] = true
    if type(r[2]) == "table" and not Secret(r[2]) then Learn(r[2].name) end
    if final then Line("sb", "FIGURES own %s %s", tag, Figures(r[2])) end
    if full then Line("sb", "ROW own %s %s: %s", tag, st, text)
    else Line("sb", "ROW own %s %s (rows=%s)", tag, st, tostring(n)) end
    -- another player's row: the first whose guid isn't ours
    local other, ost, otext
    for i = 1, math.min(type(n) == "number" and n or 2, 40) do
        local s2, r2, t2 = Call(C_PvP and C_PvP.GetScoreInfo, i)
        local row = r2[2]
        local g = Get(row, "guid")
        if s2 ~= "no" and (Secret(g) or Secret(guid) or g ~= guid) then
            other, ost, otext = row, s2, t2
            break
        end
        ost, otext = s2, t2
    end
    Mark("sbother" .. sfx, ost or "no", otext, ctx)
    if full then
        Line("sb", "ROW other %s %s name=%s: %s", tag, ost or "no", Shape(Get(other, "name")), otext or "-")
        if final then Line("sb", "FIGURES other %s %s", tag, Figures(other)) end
        Probe("columns", "sb", "COLUMNS " .. tag, C_PvP and C_PvP.GetMatchPVPStatColumns)
    end
    if cur then cur.ownLogged = own end
end

-- Every row: names read, who is in your guild or on your friends list or in
-- your raid, mixed-faction teams, each side's classes. At the end, each row
-- is written out (the names 3.9 would keep for "fought beside").
local function AllRows(tag)
    local n = Safe(GetNumBattlefieldScores)
    if type(n) ~= "number" then
        Mark("allrows", n == nil and "hidden" or "no")
        Line("end", "ALLROWS %s rows=%s", tag, D(n))
        return
    end
    local guild = RosterNames()
    local friends = FriendNames()
    local raid = RaidNames()
    local names, hidden, mixed, inGuild, inFriends, inRaid, figs = 0, 0, 0, 0, 0, 0, 0
    local comp = { [0] = {}, [1] = {} }
    for i = 1, math.min(n, 80) do
        local _, r = Call(C_PvP and C_PvP.GetScoreInfo, i)
        local row = r[2]
        if type(row) == "table" and not Secret(row) then
            local b = Bare(row.name)
            if b then
                names = names + 1
                if guild[b] then inGuild = inGuild + 1 end
                if friends[b] then inFriends = inFriends + 1 end
                if raid[b] then inRaid = inRaid + 1 end
            else
                hidden = hidden + 1
            end
            local team, race = row.faction, Str(row.raceName)
            local class = Str(row.classToken) or Str(row.className)
            if not Secret(team) and type(team) == "number" and comp[team] then
                local c = class or "?"
                comp[team][c] = (comp[team][c] or 0) + 1
                if race and RACE_SIDE[race] ~= nil and RACE_SIDE[race] ~= team then mixed = mixed + 1 end
            end
            if not Secret(row.killingBlows) and row.killingBlows ~= nil then figs = figs + 1 end
            if tag == "END" then
                Line("end", "ROW %d %s race=%s class=%s", i, Figures(row), D(row.raceName), D(class))
            end
        else
            hidden = hidden + 1
        end
    end
    local function side(t)
        local parts = {}
        for c, k in pairs(t) do parts[#parts + 1] = c .. " " .. k end
        table.sort(parts)
        return table.concat(parts, ", ")
    end
    Mark("allrows", names > 0 and (hidden > 0 and "part" or "yes") or "hidden", tostring(names))
    Line("end", "ALLROWS %s rows=%d names=%d hidden=%d figures=%d guild=%d friends=%d raid=%d mixedFaction=%d",
        tag, n, names, hidden, figs, inGuild, inFriends, inRaid, mixed)
    Line("end", "TEAMS %s Horde: %s | Alliance: %s", tag, side(comp[0]), side(comp[1]))
end

---------------------------------------------------------------------------
-- The score at the top (probe2 cut it at 60 characters, before the numbers)
---------------------------------------------------------------------------

local VIS = {
    "GetDoubleStatusBarWidgetVisualizationInfo", "GetIconAndTextWidgetVisualizationInfo",
    "GetTextWithStateWidgetVisualizationInfo", "GetDoubleStateIconRowVisualizationInfo",
    "GetStatusBarWidgetVisualizationInfo", "GetCaptureBarWidgetVisualizationInfo",
    "GetIconTextAndBackgroundWidgetVisualizationInfo",
}
local WFIELDS = { "leftBarValue", "leftBarMax", "rightBarValue", "rightBarMax", "barValue", "barMax",
    "text", "state", "shownState", "leftIcons", "rightIcons" }

-- A widget's values, flat: "Double left=1200 ...". nil if nothing reads.
local function WidgetText(id)
    local W = C_UIWidgetManager
    if not W or Secret(id) then return nil end
    for _, fn in ipairs(VIS) do
        local _, r = Call(W[fn], id)
        local info = r[2]
        if Secret(info) then return fn:gsub("^Get", ""):gsub("WidgetVisualizationInfo$", "") .. " SEC" end
        if type(info) == "table" then
            local parts = { (fn:gsub("^Get", ""):gsub("WidgetVisualizationInfo$", ""):gsub("VisualizationInfo$", "")) }
            for _, k in ipairs(WFIELDS) do
                local v = info[k]
                if v ~= nil then
                    local d = D(v)
                    if type(v) == "table" and not Secret(v) then d = "#" .. #v end
                    parts[#parts + 1] = k .. "=" .. d
                end
            end
            return table.concat(parts, " ")
        end
    end
    return nil
end

local function SetIDs()
    local W = C_UIWidgetManager
    if not W then return {} end
    local ids = {}
    for _, f in ipairs({ "GetTopCenterWidgetSetID", "GetBelowMinimapWidgetSetID" }) do
        local s = Safe(W[f])
        if s and not Secret(s) then ids[#ids + 1] = s end
    end
    return ids
end

-- Log a widget when its values change; at most one line per widget every
-- 10 s (the rest wait, the newest kept) so Arathi's ticking score fits.
local function ScoreChange(id, force)
    if not cur or Secret(id) or id == nil then return end
    local text = WidgetText(id)
    if not text then return end
    Mark("score", text:find("SEC") and "hidden" or "yes", id .. " " .. text)
    if cur.scoreText[id] == text and not force then return end
    cur.scoreText[id] = text
    local last = cur.scoreAt[id]
    if force or not last or Now() - last >= 10 then
        cur.scoreAt[id] = Now()
        cur.scorePending[id] = nil
        Line("score", "SCORE %s %s", tostring(id), text)
    else
        cur.scorePending[id] = text
    end
end

local function ScoreFlush(all)
    if not cur then return end
    for id, text in pairs(cur.scorePending) do
        if all or Now() - (cur.scoreAt[id] or 0) >= 10 then
            cur.scorePending[id] = nil
            cur.scoreAt[id] = Now()
            Line("score", "SCORE %s %s", tostring(id), text)
        end
    end
end

local function Widgets(tag)
    local W = C_UIWidgetManager
    if not W then Mark("widgets", "missing") return end
    local parts = {}
    for _, set in ipairs(SetIDs()) do
        local st, r = Call(W.GetAllWidgetsBySetID, set)
        local list = r[2]
        Mark("widgets", st)
        if type(list) == "table" and not Secret(list) then
            for i, w in ipairs(list) do
                if i > 10 then break end
                local id = Get(w, "widgetID")
                if tag then
                    local text = WidgetText(id)
                    if text then parts[#parts + 1] = D(id) .. " " .. text end
                else
                    ScoreChange(id)
                end
            end
        end
    end
    if tag then Line("end", "WIDGETS %s %s", tag, table.concat(parts, "; ")) end
end

local function MatchState(tag)
    local sfx = tag == "END" and "End" or ""
    Probe("winner" .. sfx, "misc", tag .. " GetBattlefieldWinner", GetBattlefieldWinner)
    Probe("winner2" .. sfx, "misc", tag .. " C_PvP.GetActiveMatchWinner", C_PvP and C_PvP.GetActiveMatchWinner)
    Probe("state" .. sfx, "misc", tag .. " C_PvP.GetActiveMatchState", C_PvP and C_PvP.GetActiveMatchState)
    Probe("duration" .. sfx, "misc", tag .. " C_PvP.GetActiveMatchDuration", C_PvP and C_PvP.GetActiveMatchDuration)
    Probe("runtime" .. sfx, "misc", tag .. " GetBattlefieldInstanceRunTime", GetBattlefieldInstanceRunTime)
    Line("misc", "%s CLOCK server=%s runtime=%s", tag, D(ServerTime()), D(RunTime()))
end

local SelfTest -- below

local function Score(final)
    if RequestBattlefieldScoreData then pcall(RequestBattlefieldScoreData) end
    C_Timer.After(1, function()
        pcall(Rows, final)
        if final then
            pcall(AllRows, "END")
            pcall(People, "END")
            return
        end
        pcall(Widgets)
        local fst, fr = Probe("flags", nil, nil, GetNumBattlefieldFlagPositions)
        local ftext = fst .. ": " .. DescAll(fr, 2)
        -- Warsong: where each flag is (the vanilla call; maybe the only position-like read inside)
        if type(fr[2]) == "number" and not Secret(fr[2]) then
            for i = 1, math.min(fr[2], 2) do
                local _, _, t = Call(GetBattlefieldFlagPosition, i)
                ftext = ftext .. " | " .. i .. ": " .. t
            end
        end
        if cur and cur.lastFlags ~= ftext then
            cur.lastFlags = ftext
            Line("flag", "FLAGS %s", ftext)
        end
        local rt = RunTime()
        Probe("runtime", nil, nil, GetBattlefieldInstanceRunTime)
        if cur and type(rt) == "number" then cur.lastRt = rt end
        -- every row's names once, a minute after the gates (the raid and the enemy's make-up)
        if cur and cur.gatesAt and not cur.midRows and Now() - cur.gatesAt >= 60 then
            cur.midRows = true
            pcall(AllRows, "MID")
            pcall(People, "MID")
        end
    end)
end

-- Landmarks: log the first reading in full, then each change.
local function Landmarks(tag)
    local m = MapID()
    local A = C_AreaPoiInfo
    local st, r = Call(A and A.GetAreaPOIForMap, m)
    local ids = r[2]
    Mark("pois", st, ("map %s: %s"):format(tostring(m), D(ids)))
    if type(ids) ~= "table" or Secret(ids) then
        Line("poi", "POI %s list %s", tag, st)
        return
    end
    local seen = cur and cur.pois or {}
    local changed = 0
    for _, id in ipairs(ids) do
        local ist, ir = Call(A.GetAreaPOIInfo, m, id)
        local p = ir[2]
        local name = D(Get(p, "name"))
        local look = D(Get(p, "atlasName")) .. "/" .. D(Get(p, "textureIndex"))
        Mark("poiinfo", ist, name .. " " .. look)
        local key = Secret(id) and "SEC" or tostring(id)
        local was = seen[key]
        if was ~= look then
            changed = changed + 1
            local _, _, left = Call(A.GetAreaPOISecondsLeft, id)
            Line("poi", "POI %s %s %s %s left=%s%s", tag, key, name, look, left,
                was and (" was " .. was) or "")
            seen[key] = look
            -- your flag click, then this landmark turning: route b + d
            local o = cur and cur.lastOpen
            if o and Now() - o.t <= 5 and was and tag ~= "enter" then
                Mark("takelink", "yes", name)
                Line("take", "LINK landmark %s %s turned %.1fs after your Opening at %s", key, name, Now() - o.t, tostring(o.sub))
            end
        end
    end
    if cur then
        cur.pois = seen
        if changed > 0 then Where("poi-change", true) end
    end
end

-- Your buffs: the flag buff always; any other buff only the first time it
-- appears in a match (enough to see whether buffs read at all). probe2:
-- reading by index errors in a match ("secret while tainted"), so probe3
-- also tries by spell ID and the event's own list.
local function Auras(info)
    local seen = cur.auras
    -- by spell ID
    for id in pairs(FLAG_BUFFS) do
        local st = Call(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, id)
        Mark("auraid", st)
    end
    -- the event's payload
    if info ~= nil then
        if Secret(info) then Mark("auraevt", "hidden")
        elseif type(info) == "table" and type(info.addedAuras) == "table" and not Secret(info.addedAuras) then
            for _, a in ipairs(info.addedAuras) do
                local id, name = Get(a, "spellId"), Get(a, "name")
                if Secret(id) or Secret(name) then Mark("auraevt", "hidden")
                else
                    Mark("auraevt", id and "yes" or "no", tostring(id))
                    if id and not cur.auraEvt[id] then
                        cur.auraEvt[id] = true
                        Line("aura", "AURA event added %s %s", tostring(id), tostring(name))
                    end
                end
            end
        end
    end
    local now, yes, sec, first = {}, 0, 0, "no"
    for i = 1, 40 do
        local st, r = Call(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")
        if st == "missing" then st, r = Call(UnitBuff, "player", i) end
        if st == "no" or st == "missing" or st == "error" then
            if i == 1 then first = st end
            if st == "error" and not cur.auraErr then
                cur.auraErr = true
                Line("aura", "AURA read %d failed: %s", i, select(3, Call(C_UnitAuras and C_UnitAuras.GetAuraDataByIndex, "player", i, "HELPFUL")))
            end
            break
        end
        local a = r[2]
        local id, name
        if type(a) == "table" then id, name = Get(a, "spellId"), Get(a, "name")
        else id, name = r[11], r[2] end -- UnitBuff: name, ..., spellId (10th)
        if Secret(id) or Secret(name) then
            sec = sec + 1
        else
            yes = yes + 1
            if id then now[id] = name or true end
        end
    end
    Mark("auras", sec > 0 and (yes > 0 and "part" or "hidden") or (yes > 0 and "yes" or first))
    for id, name in pairs(now) do
        if not seen[id] then
            seen[id] = 1
            if FLAG_BUFFS[id] or (type(name) == "string" and name:find("Flag")) then
                FLAG_BUFFS[id] = true
                Mark("flagbuff", "yes", tostring(name))
                Line("aura", "AURA flag on %s %s", tostring(id), tostring(name))
                Where("flag-on", true)
            elseif not cur.auraFirst[id] then
                cur.auraFirst[id] = true
                Line("aura", "AURA new %s %s", tostring(id), tostring(name))
            end
        end
    end
    for id in pairs(seen) do
        if not now[id] then
            seen[id] = nil
            if FLAG_BUFFS[id] then
                Line("aura", "AURA flag off %s", tostring(id))
                Where("flag-off", true)
            end
        end
    end
end

-- Your casts. The flag click (Opening) every time, start to finish, with
-- where you stood; anything not in your spellbook every time it ends;
-- spellbook spells twice a match.
local function Cast(event, unit, castGUID, spellID)
    local what = event:sub(16)
    if Secret(spellID) then
        Mark("cast", "hidden")
        Line("cast", "CAST %s spell=SEC", what)
        return
    end
    local id = tonumber(spellID)
    local name = Safe(C_Spell and C_Spell.GetSpellName, id) or Safe(GetSpellInfo, id)
    local opening = (id and ALWAYS_CAST[id]) or name == "Opening"
    local ends = what == "SUCCEEDED" or what == "INTERRUPTED" or what == "FAILED"
    if opening then
        local text, sub = Where("cast", false)
        if what == "START" or what == "CHANNEL_START" then cur.lastStart = Now() end
        if what == "SUCCEEDED" then
            cur.lastOpen = { t = Now(), sub = sub }
            Mark("opening", "yes", tostring(sub))
        end
        Line("take", "CAST %s %s %s %s%s", what, tostring(spellID), tostring(name), text,
            (ends and cur.lastStart) and (" (%.1fs after start)"):format(Now() - cur.lastStart) or "")
        return
    end
    if not ends then return end -- starts and stops of anything else: noise
    Mark("cast", spellID and "yes" or "no", tostring(spellID))
    local known = id and Safe(IsPlayerSpell, id)
    cur.casts[id or 0] = (cur.casts[id or 0] or 0) + 1
    if known and cur.casts[id] > 2 then return end
    Line("cast", "CAST %s %s %s known=%s %s", what, tostring(spellID), tostring(name),
        tostring(known), (Where("cast", false)))
end

local VERBS = { "claims", "has assaulted", "has defended", "has taken", "picked up", "dropped",
    "returned", "captured", "has begun", "wins", "destroyed", "near victory" }

local function SystemMessage(event, msg, name1, _, _, name2)
    local side = event:sub(20)
    local text = Secret(msg) and "SEC" or D(msg)
    Mark("bgmsg", Secret(msg) and "hidden" or (msg and msg ~= "" and "yes" or "no"), text)
    local nameSt = (Secret(name1) or Secret(name2)) and "hidden"
        or (((type(name1) == "string" and name1 ~= "") or (type(name2) == "string" and name2 ~= "")) and "yes" or "no")
    Mark("bgnames", nameSt, D(name1) .. " / " .. D(name2))
    -- whether a message names you, when it can be read at all
    local me = FullName() or Str(ns.myName)
    local mine, verb = "?", "-"
    local m = Str(msg)
    if m and me then
        mine = (m:find(me, 1, true) and "yes" or "no")
        for _, v in ipairs(VERBS) do
            if m:find(v, 1, true) then verb = v break end
        end
    end
    -- the long tail ("If left unchallenged...") cut so the base's name stays
    if m then text = D((m:gsub("%s+If left unchallenged.*$", ""))) end
    Line("msg", "MSG %s %s name1=%s(%s) name2=%s(%s) mentionsYou=%s verb=%s", side, text,
        D(name1), Shape(name1), D(name2), Shape(name2), mine, verb)
    if mine == "yes" then
        Mark("msgyou", "yes", verb)
        local o = cur.lastOpen
        if o and Now() - o.t <= 5 then
            Line("take", "LINK message \"%s\" %.1fs after your Opening at %s", verb, Now() - o.t, tostring(o.sub))
        end
    end
end

-- Your target (check 13): whether its name, class, side and health read.
local function Target()
    local ctx = Ctx()
    local exists = Safe(UnitExists, "target")
    if exists ~= true then return end
    local parts = {}
    for _, q in ipairs({ { "tname", UnitName }, { "tclass", UnitClass }, { "tplayer", UnitIsPlayer },
        { "tfaction", UnitFactionGroup }, { "thealth", UnitHealth } }) do
        local st, _, text = Call(q[2], "target")
        Mark(q[1], st, nil, ctx)
        parts[#parts + 1] = q[1]:sub(2) .. "=" .. st .. (st == "yes" and q[1] ~= "tname" and (":" .. text) or "")
    end
    local est, er = Call(UnitIsEnemy, "player", "target")
    Mark("tenemy", est, nil, ctx)
    parts[#parts + 1] = "enemy=" .. est .. (est == "yes" and (":" .. D(er[2])) or "")
    Line("target", "TARGET %s", table.concat(parts, " "))
end

---------------------------------------------------------------------------
-- Addon messages: what arrives inside, on which channel (any circle), and a
-- whisper to yourself to see whether sending works there.
---------------------------------------------------------------------------

function SelfTest(tag)
    if not (C_ChatInfo and C_ChatInfo.SendAddonMessage) then
        Mark("selftest", "missing")
        return
    end
    local me = FullName()
    if not me then
        -- never guess a name: a wrong one prints "No player named ..." in chat
        Mark("selftest", "no", tag .. " no First Last name yet")
        Line("addon", "SELFTEST %s skipped: your First Last name isn't known yet (it's learned from your scoreboard row)", tag)
        return
    end
    local lst, lr = Call(C_ChatInfo.InChatMessagingLockdown)
    local st, r, text = Call(C_ChatInfo.SendAddonMessage, PROBE_PREFIX, "t|" .. tag, "WHISPER", me)
    local res = r[2]
    local ok = st ~= "error" and not Secret(res) and (res == true or res == 0 or res == nil)
    Mark("selftest", ok and "yes" or (st == "error" and "error" or "no"), tag .. " " .. text)
    local s = Store()
    s.selfSent = s.selfSent or {}
    s.selfSent[tag] = Now()
    Line("addon", "SELFTEST send %s to %s(%s): %s %s; lockdown %s %s", tag, me, Shape(me), st, text, lst, D(lr[2]))
    return true
end

local function AddonMessage(prefix, text, channel, sender)
    if Secret(prefix) or Secret(channel) then
        if cur then Mark("addonin", "hidden") end
        return
    end
    if prefix == PROBE_PREFIX then
        local tag = Str(text) and text:match("^t|(.*)$") or "?"
        local sent = store and store.selfSent and store.selfSent[tag]
        Mark("selfecho", "yes", tag)
        Line("addon", "SELFTEST echo %s on %s from %s(%s) after %s", tag, tostring(channel), D(sender), Shape(sender),
            sent and ("%.1fs"):format(Now() - sent) or "?")
        return
    end
    if not cur then return end
    local who = prefix == ns.C.COMM and "Warpath" or "other"
    local key = who .. "/" .. tostring(channel)
    cur.addon[key] = (cur.addon[key] or 0) + 1
    if who == "Warpath" then Mark("addonin", "yes", tostring(channel)) end
    if cur.addon[key] <= 5 then
        local t = Str(text)
        Line("addon", "ADDON %s prefix=%s channel=%s from=%s(%s) %s", who, prefix, tostring(channel), D(sender), Shape(sender),
            who == "Warpath" and D(t and t:sub(1, 40)) or ("len=" .. (t and #t or "SEC")))
    end
end

---------------------------------------------------------------------------
-- A match
---------------------------------------------------------------------------

local function InBattleground()
    local ok, inside, kind = pcall(IsInInstance)
    if ok and not Secret(kind) and kind == "pvp" then return true end
    local ok2, _, itype = pcall(GetInstanceInfo)
    return ok2 and not Secret(itype) and itype == "pvp" or false
end

local function InstanceName()
    local ok, name = pcall(GetInstanceInfo)
    return ok and Str(name) or nil
end

local function Begin(reload)
    cur = { t0 = Now(), n = {}, drops = {}, pois = {}, auras = {}, auraFirst = {}, auraEvt = {}, casts = {},
        ownLogged = {}, zone = {}, addon = {}, scoreText = {}, scoreAt = {}, scorePending = {},
        cost = { ms = 0, max = 0, ev = {} } }
    local st, r, text = Call(GetInstanceInfo)
    Mark("instance", st, text)
    local match = { at = date("%Y-%m-%d %H:%M"), name = D(r[2]), map = MapID(), reload = reload or nil,
        build = BUILD, lines = {}, server = ServerTime() }
    cur.match = match
    cur.name = InstanceName()
    local s = Store()
    s.matches[#s.matches + 1] = match
    while #s.matches > 20 do table.remove(s.matches, 1) end
    for i = 1, #s.matches - KEEP_LOGS do s.matches[i].lines = nil end
    Line(nil, "BEGIN %s %s instance: %s", BUILD, reload and "(after reload)" or "", text)
    -- a match left open by a reload, a disconnect or a crash: same battleground, not long ago
    local open = s.open
    local srv = ServerTime()
    if type(open) == "table" and open.name == cur.name and type(srv) == "number" and type(open.server) == "number"
        and srv - open.server < 3 * 3600 then
        match.resumed = open.at
        Line("end", "RESUME? a %s match left open %ds ago (server clock), begun %s; reload=%s",
            tostring(open.name), srv - open.server, tostring(open.at), tostring(reload))
    end
    s.open = { name = cur.name, at = match.at, server = srv }
    local rt = RunTime()
    Line("end", "CLOCK enter server=%s runtime=%s (a join after the gates shows a runtime past the start)",
        D(srv), D(rt))
    Battlegrounds()
    Where("enter", true)
    if match.map then Art(match.map) end
    Probe("graveyards", "misc", "GRAVEYARDS", C_DeathInfo and C_DeathInfo.GetGraveyardsForMap, match.map)
    Reputation("enter")
    Marks("enter")
    People("enter")
    Landmarks("enter")
    pcall(Auras)
    Score(false)
    cur.scoreTicker = C_Timer.NewTicker(30, function() pcall(Score, false) end)
    cur.whereTicker = C_Timer.NewTicker(5, function()
        pcall(Where, "tick", false)
        pcall(ScoreFlush)
    end)
    C_Timer.After(10, function()
        if cur then Line("end", "CLOCK enter+10s runtime=%s", D(RunTime())) end
    end)
end

local function Finish(why)
    local m = cur
    if m.scoreTicker then m.scoreTicker:Cancel() end
    if m.whereTicker then m.whereTicker:Cancel() end
    m.match.secs = math.floor(Now() - m.t0)
    m.match.dropped = m.dropped
    if not m.match.complete then
        m.match.early = true
        Line("end", "LEFT before the end (no PVP_MATCH_COMPLETE)")
    end
    ScoreFlush(true)
    -- seconds in each subzone, in and out of a fight
    local zones = {}
    for k, v in pairs(m.zone) do zones[#zones + 1] = { k, v } end
    table.sort(zones, function(a, b) return a[2] > b[2] end)
    local parts = {}
    for i, z in ipairs(zones) do
        parts[#parts + 1] = z[1] .. " " .. z[2] .. "s"
        if #parts == 8 or i == #zones then
            Line("end", "ZONETIME %s", table.concat(parts, ", "))
            parts = {}
        end
    end
    local addon = {}
    for k, v in pairs(m.addon) do addon[#addon + 1] = k .. "=" .. v end
    table.sort(addon)
    Line("end", "ADDONMSG received %s", #addon > 0 and table.concat(addon, " ") or "none")
    -- cost: the probe's own time in this match
    local busy = {}
    for e, t in pairs(m.cost.ev) do busy[#busy + 1] = { e, t } end
    table.sort(busy, function(a, b) return a[2].ms > b[2].ms end)
    local top = {}
    for i = 1, math.min(#busy, 5) do top[i] = ("%s %d x %.0fms"):format(busy[i][1], busy[i][2].n, busy[i][2].ms) end
    Line("end", "COST %.0fms in all; worst %.1fms (%s); busiest: %s; nameplates max %s, enemies max %s",
        m.cost.ms, m.cost.max, tostring(m.cost.maxEv), table.concat(top, ", "),
        tostring(m.platesMax), tostring(m.enemyMax))
    local drops = {}
    for k, v in pairs(m.drops) do drops[#drops + 1] = k .. "=" .. v end
    table.sort(drops)
    Line(nil, "LEAVE%s after %ds (%d lines over a kind's limit dropped%s)", why and (" (" .. why .. ")") or "",
        m.match.secs, m.dropped or 0, #drops > 0 and (": " .. table.concat(drops, " ")) or "")
    cur = nil
    Store().open = nil
    lastLeave = Now() -- for the reputation, loot and deserter just after
    -- reputation a few seconds after leaving, so an end-of-match bonus is in
    C_Timer.After(5, function()
        pcall(Reputation, "left+5s")
        pcall(Marks, "left+5s")
        local st, _, text = Call(C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID, DESERTER)
        Mark("deserter", st, text)
        Line("rep", "DESERTER left+5s %s: %s", st, text)
    end)
    C_Timer.After(30, function() pcall(Reputation, "left+30s") end)
end

local function Complete()
    if not cur then return end
    cur.match.complete = true
    cur.ending = true
    Line(nil, "PVP_MATCH_COMPLETE")
    MatchState("END")
    Widgets("END")
    Score(true)
    C_Timer.After(4, function() if cur then pcall(Rows, true) end end)
    local _, r = Call(GetBattlefieldWinner)
    cur.match.winner = D(r[2])
end

-- Login, outside: the list, the art and your standing, so these answers
-- don't wait for a match; plus how the roster spells a name (check 18).
local function Baseline()
    local s = Store()
    if not s.baseline then
        s.baseline = date("%Y-%m-%d %H:%M")
        Line(nil, "BASELINE (outside a match)")
        Battlegrounds()
        for _, m in ipairs(BG_MAPS) do Art(m) end
        Reputation("login")
        local _, r = Call(GetGuildRosterInfo, 1)
        Line("misc", "ROSTER name=%s(%s)", D(r[2]), Shape(r[2]))
        Line("misc", "ME name=%s full=%s", D(ns.myName), D(ns.myFull))
    end
    -- probe3's own, once: people, the self-whisper outside (the control), marks
    if not s.baseline3 then
        s.baseline3 = date("%Y-%m-%d %H:%M")
        Line(nil, "BASELINE probe3 (outside a match)")
        Battlegrounds()
        People("login")
        Marks("login")
    end
    -- the control whisper outside a match, once your First Last name is known
    if not s.selfLogin and SelfTest("login") then s.selfLogin = date("%Y-%m-%d %H:%M") end
end

-- The queue: each change of status (which battleground, how long you waited).
local function Queue()
    local max = Safe(GetMaxBattlefieldID) or 3
    if type(max) ~= "number" then max = 3 end
    local s = Store()
    s.queue = s.queue or {}
    for i = 1, math.min(max, 5) do
        local st, r = Call(GetBattlefieldStatus, i)
        local status = Str(r[2])
        Mark("queue", st, D(r[3]))
        local text = ("%s %s"):format(D(r[2]), D(r[3]))
        if s.queue[i] ~= text then
            s.queue[i] = text
            local _, _, waited = Call(GetBattlefieldTimeWaited, i)
            local _, _, est = Call(GetBattlefieldEstimatedWaitTime, i)
            Line("queue", "QUEUE %d %s: %s waited=%s estimate=%s", i, st, DescAll(r, 2), waited, est)
        end
        if status == nil and st == "missing" then break end
    end
end

local EVENTS = {
    "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "ZONE_CHANGED_NEW_AREA", "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS", "PVP_MATCH_ACTIVE", "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE",
    "UPDATE_BATTLEFIELD_SCORE", "UPDATE_BATTLEFIELD_STATUS", "UPDATE_UI_WIDGET",
    "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL",
    "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_LOOT", "CHAT_MSG_ADDON", "CHAT_MSG_SYSTEM", "PLAYER_TARGET_CHANGED",
    "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN", "MACRO_ACTION_BLOCKED",
    "AREA_POIS_UPDATED", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "UPDATE_FACTION", "CHAT_MSG_COMBAT_FACTION_CHANGE",
}

local function AfterLeave() return lastLeave and Now() - lastLeave >= 0 and Now() - lastLeave < 60 end

local function OnEvent(event, a1, a2, a3, a4, a5)
    if event == "PLAYER_LOGIN" then
        if C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix then
            pcall(C_ChatInfo.RegisterAddonMessagePrefix, PROBE_PREFIX)
        end
        C_Timer.After(8, function() pcall(Baseline) end)
        return
    end
    if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
        local inside = InBattleground()
        if inside and cur then
            -- straight into the next match without leaving: a new instance
            -- (its clock starts again) or another battleground
            local rt, name = RunTime(), InstanceName()
            if (type(rt) == "number" and type(cur.lastRt) == "number" and rt + 5000 < cur.lastRt)
                or (name and cur.name and name ~= cur.name) then
                Line("end", "NEW MATCH without leaving (runtime %s, was %s; %s, was %s)", D(rt), D(cur.lastRt),
                    tostring(name), tostring(cur.name))
                Finish("into the next match")
                Begin(false)
            end
        elseif inside then Begin(event == "PLAYER_ENTERING_WORLD" and a2 == true)
        elseif cur then Finish() end
        return
    end
    if event == "PLAYER_LEAVING_WORLD" then
        -- a loading screen: leaving, a reload or a logout. Does the final
        -- scoreboard still read this late (a quick click on Leave)?
        if cur then
            cur.ending = true
            Line("end", "LEAVING-WORLD complete=%s", tostring(cur.match.complete))
            pcall(Rows, true, "LEAVE")
        end
        return
    end
    if event == "UPDATE_FACTION" or event == "CHAT_MSG_COMBAT_FACTION_CHANGE" then
        -- the match and the minute after only: these fire at every turn-in too
        if cur or AfterLeave() then Line("rep", "%s %s", event, D(a1)) end
        return
    end
    if event == "CHAT_MSG_LOOT" then
        if cur or AfterLeave() then Line("loot", "LOOT %s", D(a1)) end
        return
    end
    if event == "UPDATE_BATTLEFIELD_STATUS" then pcall(Queue) return end
    if event == "CHAT_MSG_ADDON" then AddonMessage(a1, a2, a3, a4) return end
    if event == "CHAT_MSG_SYSTEM" then
        -- "No player named '%s' is currently playing." within 10 s of a test whisper
        local text, last = Str(a1), nil
        for _, t in pairs(store and store.selfSent or {}) do if not last or t > last then last = t end end
        if text and last and Now() - last <= 10 and text:find("No player named", 1, true) then
            Mark("selfecho", "no", text)
            Line("addon", "SELFTEST refused: %s", D(text))
        end
        return
    end
    if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" or event == "MACRO_ACTION_BLOCKED" then
        Mark("taint", "yes", D(a1) .. " " .. D(a2))
        local s = Store()
        s.taintOut = (s.taintOut or 0) + 1
        if cur or s.taintOut <= 30 then Line("taint", "TAINT %s %s %s", event, D(a1), D(a2)) end
        return
    end
    if event == "CHAT_MSG_COMBAT_HONOR_GAIN" then
        -- outdoors too: in classic the line names who died
        local st = Secret(a1) and "hidden" or (Str(a1) and "yes" or "no")
        Mark("honormsg", st, Str(a1))
        local s = Store()
        s.honorOut = (s.honorOut or 0) + (cur and 0 or 1)
        if cur or s.honorOut <= 10 then Line("honor", "HONOR %s", D(a1)) end
        return
    end
    if not cur then return end
    if event:find("^CHAT_MSG_BG_SYSTEM_") then
        SystemMessage(event, a1, a2, a3, a4, a5)
    elseif event == "AREA_POIS_UPDATED" then
        Landmarks("upd")
    elseif event == "UNIT_AURA" then
        if a1 == "player" then Auras(a2) end
    elseif event:find("^UNIT_SPELLCAST_") then
        if a1 == "player" then Cast(event, a1, a2, a3) end
    elseif event == "UPDATE_UI_WIDGET" then
        if type(a1) == "table" and not Secret(a1) then ScoreChange(a1.widgetID) end
    elseif event == "PLAYER_TARGET_CHANGED" then
        Target()
    elseif event == "PLAYER_DEAD" then
        local _, _, tgt = Call(UnitName, "target")
        Where("death", true)
        local m = MapID()
        local st, r, text = Call(C_DeathInfo and C_DeathInfo.GetDeathReleasePosition, m)
        text = XY(r[2]) or text -- probe1 wrote the vector's methods, not where it points
        Mark("release", st, text)
        Line("death", "RELEASE-TO %s %s (target then: %s)", st, text, tgt)
        Mark("death", "yes")
    elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
        Where(event == "PLAYER_ALIVE" and "alive" or "unghost", true)
    elseif event == "PLAYER_REGEN_DISABLED" then
        Where("fight-start", true)
        Score(false)
        if cur.gatesAt and not cur.fightTest then
            cur.fightTest = true
            SelfTest("fight")
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        Where("fight-end", false)
    elseif event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        Where("subzone", true)
    elseif event == "PVP_MATCH_COMPLETE" then
        Complete()
    elseif event == "UPDATE_BATTLEFIELD_SCORE" then
        cur.n.ubs = (cur.n.ubs or 0) + 1
        Mark("ubs", "yes")
    else
        Line("misc", "%s %s %s", event, D(a1), D(a2))
        MatchState(event == "PVP_MATCH_ACTIVE" and "ACTIVE" or "STATE")
        -- the gates: match state 3 (probe2), then a test whisper 30 s on
        local state = Safe(C_PvP and C_PvP.GetActiveMatchState)
        if state == 3 and not cur.gatesAt then
            cur.gatesAt = Now()
            cur.match.gatesServer = ServerTime()
            Line("end", "GATES server=%s runtime=%s", D(cur.match.gatesServer), D(RunTime()))
            C_Timer.After(30, function() if cur and not cur.gatesTest then cur.gatesTest = true SelfTest("gates+30s") end end)
        end
    end
end

-- The probe's own cost per event (debugprofilestop, if the client has it).
local function Timed(event, ...)
    local clock = debugprofilestop
    local t0 = type(clock) == "function" and clock()
    local ok, err = pcall(OnEvent, event, ...)
    if t0 and cur then
        local dt = clock() - t0
        local c = cur.cost
        c.ms = c.ms + dt
        if dt > c.max then c.max, c.maxEv = dt, event end
        local e = c.ev[event]
        if not e then e = { n = 0, ms = 0 } c.ev[event] = e end
        e.n, e.ms = e.n + 1, e.ms + dt
    end
    return ok, err
end

local frame = CreateFrame("Frame")
P.frame = frame -- the harness switches it off for a control run
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end
-- yours only: in a 40-player Alterac, every unit's buffs would be the busiest event
for _, e in ipairs({ "UNIT_AURA", "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_INTERRUPTED", "UNIT_SPELLCAST_FAILED",
    "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP" }) do
    if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, e, "player")
    else pcall(frame.RegisterEvent, frame, e) end
end
frame:SetScript("OnEvent", function(_, event, ...)
    local ok, err = Timed(event, ...)
    if not ok and store then
        Line(nil, "PROBE ERROR in %s: %s", event, Secret(err) and "SEC" or tostring(err))
    end
end)

---------------------------------------------------------------------------
-- /warpath bgprobe
---------------------------------------------------------------------------

local ORDER = {
    { "bglist", "Battleground list" }, { "queue", "Queue status" }, { "instance", "Instance info" },
    { "mapid", "Map ID" }, { "pos", "Your position" }, { "upos", "Your position (UnitPosition)" },
    { "subzone", "Subzone text" }, { "minizone", "Minimap zone text" }, { "graveyards", "Graveyard list" },
    { "sbrows", "Scoreboard rows" }, { "sbown", "Your scoreboard row" }, { "sbother", "Another player's row" },
    { "columns", "Extra columns" }, { "allrows", "Every row's name" }, { "widgets", "Score widgets" },
    { "score", "Score values" }, { "flags", "Flag positions" },
    { "ubs", "Scoreboard updates" }, { "winner", "Winner (old call)" }, { "winner2", "Winner (C_PvP)" },
    { "state", "Match state" }, { "duration", "Match duration" }, { "runtime", "Instance run time" },
    { "sbrowsEnd", "END: scoreboard rows" }, { "sbownEnd", "END: your row" }, { "sbotherEnd", "END: another row" },
    { "winnerEnd", "END: winner (old call)" }, { "winner2End", "END: winner (C_PvP)" },
    { "stateEnd", "END: match state" }, { "durationEnd", "END: duration" }, { "runtimeEnd", "END: run time" },
    { "sbrowsLeave", "LEAVING: scoreboard rows" }, { "sbownLeave", "LEAVING: your row" },
    { "bgmsg", "Battleground messages" }, { "bgnames", "Their name fields" }, { "msgyou", "Messages naming you" },
    { "pois", "Map landmarks" }, { "poiinfo", "Landmark details" },
    { "cast", "Your casts" }, { "opening", "Your flag clicks" }, { "takelink", "Click then landmark" },
    { "auras", "Your buffs" }, { "auraid", "Flag buff by ID" }, { "auraevt", "Buffs in the event" },
    { "flagbuff", "Flag buff on you" },
    { "death", "Deaths seen" }, { "release", "Release position" }, { "health", "Your health" },
    { "tname", "Target name" }, { "tclass", "Target class" }, { "tenemy", "Target is enemy" },
    { "plates", "Nameplates" }, { "plateenemy", "Nameplate enemies" },
    { "honormsg", "Honorable kill lines" },
    { "raid", "Raid names" }, { "roster", "Guild roster" }, { "friends", "Friends list" },
    { "lockdown", "Chat lockdown on" }, { "selftest", "Whisper to yourself" }, { "selfecho", "Whisper came back" },
    { "addonin", "Warpath messages in" }, { "taint", "Blocked actions (taint)" },
    { "rep", "Reputation" }, { "marks", "Marks of Honor" }, { "deserter", "Deserter read" }, { "art", "Map art tiles" },
}

local function Verdict(t)
    if not t then return nil end
    local parts = {}
    for _, k in ipairs({ "yes", "part", "hidden", "no", "error", "missing" }) do
        if t[k] then parts[#parts + 1] = k end
    end
    return table.concat(parts, "/")
end

local function Summary()
    local s = Store()
    local print = print
    print(ns.C.GOLD .. "Warpath battleground probe|r (" .. BUILD .. ", " .. #s.matches .. " matches, "
        .. #s.lines .. " general log lines)")
    for _, row in ipairs(ORDER) do
        local c = s.checks[row[1]]
        if c then
            local out, fight, unk = Verdict(c.out), Verdict(c.fight), Verdict(c.unk)
            local text = ("out: %s, fight: %s"):format(out or "-", fight or "-")
            if unk then text = text .. ", unknown: " .. unk end
            print("  " .. row[2] .. ": " .. text)
        else
            print("  " .. row[2] .. ": not seen yet")
        end
    end
    local last = s.matches[#s.matches]
    if last then
        print(("  Last match: %s %s, %ss, %s%s, %d log lines"):format(tostring(last.name), tostring(last.at),
            tostring(last.secs or "?"), last.complete and "finished" or (last.early and "left early" or "open"),
            last.resumed and ", resumed" or "", last.lines and #last.lines or 0))
    end
    if cur then print("  (recording: inside a battleground now)") end
    print("  /warpath bgprobe log [n] | log general [n] | art | clear")
end

-- The last match's log (or the general one): its last n lines.
local function Log(arg)
    local s = Store()
    local word, n = (arg or ""):match("^(%a*)%s*(%d*)$")
    local lines = s.lines
    if word ~= "general" then
        local m = cur and cur.match or s.matches[#s.matches]
        if m and m.lines then lines = m.lines end
    end
    n = tonumber(n) or 15
    for i = math.max(1, #lines - n + 1), #lines do print(lines[i]) end
end

---------------------------------------------------------------------------
-- /warpath bgprobe art: the candidate textures from section 9
---------------------------------------------------------------------------

local ART = {
    { "WSG loading", "Interface\\Glues\\LoadingScreens\\LoadScreenWarsongGulch" },
    { "AB loading", "Interface\\Glues\\LoadingScreens\\LoadScreenArathiBasin" },
    { "AV loading?", "Interface\\Glues\\LoadingScreens\\LoadScreenAlteracValley" },
    { "WSG paint", 131883 }, { "AB paint", 131820 }, { "DI paint", 8423398 }, { "AV paint", 131861 },
    { "A flag", "Interface\\WorldStateFrame\\AllianceFlag" }, { "H flag", "Interface\\WorldStateFrame\\HordeFlag" },
    { "Banner 1", "Interface\\Icons\\INV_BannerPVP_01" }, { "Banner 2", "Interface\\Icons\\INV_BannerPVP_02" },
    { "AB win", "Interface\\Icons\\Achievement_BG_winAB" }, { "POI icons", "Interface\\Minimap\\POIIcons" },
    { "Queue", "Interface\\Minimap\\Tracking\\BattleMaster" },
    { "Honor A", "Interface\\Icons\\INV_SideTab_Honor_Alliance_c60" },
    { "Honor H", "Interface\\Icons\\INV_SideTab_Honor_Horde_c60" },
    { "Mark WSG", "item", 20558 }, { "Mark AB", "item", 20559 }, { "Mark DI", "item", 274895 }, { "Mark AV", "item", 20560 },
    { "Silverwing", "item", 19506 }, { "Warsong", "item", 19505 }, { "Theramore", "item", 276504 },
    { "Darkspear", "item", 276502 }, { "Stormpike", "item", 19032 }, { "Frostwolf", "item", 19031 },
    { "Vanndar", "portrait", 11896 }, { "Drek'Thar", "portrait", 11894 },
    { "Hon bar", "atlas", "UI-Character-Info-Honor-Bar" }, { "Hon ring", "atlas", "UI-Character-Info-Honor-RewardRing" },
    { "Hon A", "atlas", "UI-Character-Info-Honor-Icon-Alliance" }, { "Hon H", "atlas", "UI-Character-Info-Honor-Icon-Horde" },
    { "AV map", "map", 1459 }, { "WSG map", "map", 1460 }, { "AB map", "map", 1461 },
}

local artFrame

local function ItemIcon(id)
    if C_Item and C_Item.RequestLoadItemDataByID then pcall(C_Item.RequestLoadItemDataByID, id) end
    return Safe(C_Item and C_Item.GetItemIconByID, id) or Safe(GetItemIcon, id)
end

local function Paint(t, a)
    local kind, v = a[2], a[3]
    if kind == "item" then
        local icon = ItemIcon(v)
        if not icon then return "no icon yet (run again)" end
        t:SetTexture(icon)
    elseif kind == "portrait" then
        t:SetTexture(134400)
        if not SetPortraitTextureFromCreatureDisplayID then return "missing" end
        SetPortraitTextureFromCreatureDisplayID(t, v)
    elseif kind == "atlas" then
        if not t.SetAtlas then return "missing" end
        t:SetAtlas(v)
    elseif kind == "map" then
        local _, r = Call(C_Map and C_Map.GetMapArtLayerTextures, v, 1)
        local tiles = r[2]
        if type(tiles) ~= "table" or not tiles[1] then return "no tiles" end
        t:SetTexture(tiles[1])
    else
        t:SetTexture(kind)
    end
    return "set"
end

local function ShowArt()
    if artFrame then artFrame:Show() end
    local cols, size, gap = 9, 64, 8
    local rows = math.ceil(#ART / cols)
    local f = artFrame
    if not f then
        f = CreateFrame("Frame", "WarpathBgProbeArt", UIParent)
        artFrame = f
        f:SetSize(cols * (size + gap) + gap, rows * (size + 24) + 40)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)
        local bg = f:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.05, 0.05, 0.05, 0.92)
        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 10, -8)
        title:SetText("Warpath bgprobe art: screenshot this (green = nothing drew)")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", 2, 2)
        f.cells = {}
    end
    local results = {}
    for i, a in ipairs(ART) do
        local c = f.cells[i]
        if not c then
            local col, row = (i - 1) % cols, math.floor((i - 1) / cols)
            local x, y = gap + col * (size + gap), -30 - row * (size + 24)
            c = {}
            c.back = f:CreateTexture(nil, "BORDER")
            c.back:SetPoint("TOPLEFT", x, y)
            c.back:SetSize(size, size)
            c.back:SetColorTexture(0.1, 0.55, 0.1, 1)
            c.tex = f:CreateTexture(nil, "ARTWORK")
            c.tex:SetPoint("TOPLEFT", x, y)
            c.tex:SetSize(size, size)
            c.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            c.label:SetPoint("TOPLEFT", x, y - size - 2)
            c.label:SetWidth(size + gap)
            c.label:SetJustifyH("LEFT")
            f.cells[i] = c
        end
        local ok, res = pcall(Paint, c.tex, a)
        local got = Safe(c.tex.GetTexture, c.tex)
        local text = ok and res or ("ERROR " .. tostring(res))
        c.label:SetText(i .. " " .. a[1])
        results[i] = ("%d %s: %s, GetTexture=%s"):format(i, a[1], text, D(got))
    end
    Store().art.cells = results
    print(ns.C.GOLD .. "Warpath|r bgprobe art: " .. #ART .. " textures shown. Screenshot the panel; if marks or tabards say 'no icon yet', run it again.")
end

function P.Command(arg)
    arg = (arg or ""):lower()
    local word, rest = arg:match("^(%S*)%s*(.-)$")
    if word == "art" then ShowArt()
    elseif word == "log" then Log(rest)
    elseif word == "clear" then
        WarpathGlobal.bgProbe = nil
        store = nil
        Store()
        print(ns.C.GOLD .. "Warpath|r bgprobe: cleared.")
    else Summary() end
end

-- for the harness
P.State = function() return cur end
