-- Warpath: RaidProbe (3.11 raids, phase 0; its own probe build only)
-- Raids are recorded as dungeon runs today (Deeds.lua). Before a raid
-- recorder is designed, this writes down what the client lets an addon read
-- inside a raid, so the design rests on facts:
--   R1. Instance: GetInstanceInfo inside a raid (type, difficulty, size),
--       and the lockouts (GetSavedInstanceInfo) before and after.
--   R2. Bosses: ENCOUNTER_START/END (id, name, difficulty, group size,
--       success), BOSS_KILL, boss1-5 unit names, boss yells and emotes.
--   R3. Group: raid or party, size, each member's name, class, level,
--       subgroup, rank, role and online flag (GetRaidRosterInfo), loot
--       method and master looter, ready checks.
--   R4. Loot: the boss's loot window (slots, links, quality), master loot
--       candidates, group rolls (START_LOOT_ROLL, LOOT_ROLLS_COMPLETE).
--       Chat loot lines and C_LootHistory are already in the deed probe.
--   R5. Deaths and wipes: who is dead, polled once a second inside a raid
--       instance (no combat log), what of it reads hidden in combat, and how
--       many were dead when each pull ended.
-- Rules (as MendProbe/DeedProbe): every read under pcall; a hidden value is
-- written as SEC and never compared or joined. One saved key,
-- WarpathGlobal.raidProbe, which Warpath ignores. It sends nothing, prints
-- nothing unasked, never registers the combat log, hooks nothing and sets no
-- Blizzard global. Own command /wpraid. Test builds only (a "-" in the
-- version); to take it out, delete this file and its .toc line.
local ADDON, ns = ...
if not (type(ns.VERSION) == "string" and ns.VERSION:find("-", 1, true)) then return end

local BUILD = "raidprobe1" -- raid2 keeps raid1's log (same saved key)
local MAX_LINES, MAX_PULLS = 3000, 60
local Secret = ns.Secret or function(v) return issecretvalue and issecretvalue(v) end

local P = {}
ns.RaidProbe = P

local function Desc(v, depth)
    if Secret(v) then return "SEC" end
    local t = type(v)
    if t == "string" then return '"' .. v:gsub("|", "||"):sub(1, 120) .. '"' end
    if t ~= "table" then return tostring(v) end
    depth = depth or 0
    if depth >= 2 then return "{..}" end
    local parts, n = {}, 0
    for k, x in pairs(v) do
        n = n + 1
        if n > 20 then parts[#parts + 1] = "..." break end
        parts[#parts + 1] = (Secret(k) and "SEC" or tostring(k)) .. "=" .. Desc(x, depth + 1)
    end
    return "{" .. table.concat(parts, " ") .. "}"
end
local function D(v)
    local ok, s = pcall(Desc, v)
    return ok and s or "ERR(desc)"
end
-- every result of fn(...), described
local function Call(fn, ...)
    if type(fn) ~= "function" then return "missing" end
    local r = { pcall(fn, ...) }
    if not r[1] then return "ERR" end
    local out = {}
    for i = 2, #r do out[#out + 1] = D(r[i]) end
    return table.concat(out, ", ")
end
-- the first result, or nil when missing, erroring or hidden
local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
end

local store
local function Store()
    if store then return store end
    if type(WarpathGlobal) ~= "table" then return nil end
    local s = WarpathGlobal.raidProbe
    if type(s) ~= "table" or s.v ~= BUILD then s = { v = BUILD, log = {}, n = {}, pulls = {} } WarpathGlobal.raidProbe = s end
    store = s
    return s
end
local function Line(fmt, ...)
    local s = Store()
    if not s then return end
    local ok, text = pcall(string.format, fmt, ...)
    s.log[#s.log + 1] = date("%m-%d %H:%M:%S ") .. (ok and text or ("FORMAT " .. tostring(fmt)))
    while #s.log > MAX_LINES do table.remove(s.log, 1) end
end
local function Count(k) local s = Store() if s then s.n[k] = (s.n[k] or 0) + 1 end end

local function InRaidInstance()
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or Secret(inside) or Secret(kind) then return false end
    return inside == true and kind == "raid"
end
-- raid2: also on in any raid group, wherever it is (a custom raid zone such
-- as this client's Hyjal may not report itself as a raid instance)
local function Active()
    if InRaidInstance() then return true end
    local ok, raid = pcall(IsInRaid)
    return ok and not Secret(raid) and raid == true
end

-- R1
local function Instance(why)
    Line("R1 %s: GetInstanceInfo=%s | IsInInstance=%s | difficulty=%s", why, Call(GetInstanceInfo),
        Call(IsInInstance), Call(GetRaidDifficultyID))
end
local function Lockouts(why)
    local n = Get(GetNumSavedInstances)
    Line("R1 %s: saved instances=%s", why, D(n))
    if type(n) ~= "number" then return end
    for i = 1, math.min(n, 20) do Line("  saved %d: %s", i, Call(GetSavedInstanceInfo, i)) end
end

-- R3
local function Units()
    local raid = Get(IsInRaid)
    local n = Get(GetNumGroupMembers) or 0
    local list = {}
    if raid then for i = 1, math.min(n, 40) do list[#list + 1] = "raid" .. i end
    else
        list[1] = "player"
        for i = 1, math.min(math.max(n - 1, 0), 4) do list[#list + 1] = "party" .. i end
    end
    return list, raid, n
end
local function Roster(why)
    local list, raid, n = Units()
    Line("R3 %s: raid=%s members=%s lootMethod=%s leader=%s", why, D(raid), D(n), Call(GetLootMethod), D(Get(UnitIsGroupLeader, "player")))
    if raid then
        for i = 1, math.min(n, 40) do Line("  %d: %s", i, Call(GetRaidRosterInfo, i)) end
    else
        for _, u in ipairs(list) do
            Line("  %s: name=%s class=%s level=%s role=%s", u, Call(UnitFullName or UnitName, u), Call(UnitClass, u),
                Call(UnitLevel, u), Call(UnitGroupRolesAssigned, u))
        end
    end
end

-- R5: who is dead, read once a second inside a raid
local dead, pull = {}, nil
local function Poll()
    if not Active() then return end
    local list = Units()
    for _, u in ipairs(list) do
        local okN, name = pcall(UnitName, u)
        local okD, isDead = pcall(UnitIsDeadOrGhost, u)
        if not okD then Count("R5 dead read ERR")
        elseif Secret(isDead) then Count("R5 dead read SEC")
        elseif okN and not Secret(name) and type(name) == "string" then
            if isDead and not dead[name] then
                dead[name] = true
                Count("R5 death seen")
                Line("R5 died: %s (%s) inCombat=%s pull=%s", name, u, D(Get(InCombatLockdown)), pull and D(pull.name) or "-")
                if pull then pull.deaths = (pull.deaths or 0) + 1 end
            elseif not isDead and dead[name] then
                dead[name] = nil
                Line("R5 up again: %s (%s)", name, u)
            end
        elseif okN then Count("R5 name read SEC") end
    end
end
local function DeadNow()
    local n = 0
    for _ in pairs(dead) do n = n + 1 end
    return n
end

local function Bosses(why)
    for i = 1, 5 do
        local u = "boss" .. i
        if Get(UnitExists, u) then
            Line("R2 %s %s: name=%s guid=%s level=%s health=%s/%s", why, u, Call(UnitName, u), Call(UnitGUID, u),
                Call(UnitLevel, u), Call(UnitHealth, u), Call(UnitHealthMax, u))
        end
    end
end

-- R4: the loot window of a boss
local function LootWindow()
    local n = Get(GetNumLootItems)
    Line("R4 loot window: items=%s", D(n))
    if type(n) ~= "number" then return end
    for i = 1, math.min(n, 20) do
        Line("  slot %d: info=%s | link=%s", i, Call(GetLootSlotInfo, i), Call(GetLootSlotLink, i))
    end
end

local frame = CreateFrame("Frame")
local H = {}
H.PLAYER_ENTERING_WORLD = function() Instance("entering world") if Active() then Lockouts("in raid") Roster("in raid") end end
H.ZONE_CHANGED_NEW_AREA = function() Instance("zone changed") end
H.UPDATE_INSTANCE_INFO = function() if Active() then Lockouts("instance info") end end
H.ENCOUNTER_START = function(id, name, diff, size)
    pull = { id = Secret(id) and "SEC" or id, name = Secret(name) and "SEC" or name, diff = Secret(diff) and "SEC" or diff,
        size = Secret(size) and "SEC" or size, start = time(), deadAtStart = DeadNow(), deaths = 0 }
    Line("R2 ENCOUNTER_START id=%s name=%s diff=%s size=%s", D(id), D(name), D(diff), D(size))
    Roster("pull")
    Bosses("pull")
end
H.ENCOUNTER_END = function(id, name, diff, size, success)
    Line("R2 ENCOUNTER_END id=%s name=%s diff=%s size=%s success=%s dead=%d", D(id), D(name), D(diff), D(size), D(success), DeadNow())
    local s = Store()
    local p = pull or { id = Secret(id) and "SEC" or id, name = Secret(name) and "SEC" or name }
    p.stop, p.success, p.deadAtEnd = time(), (not Secret(success)) and success or "SEC", DeadNow()
    p.members = select(3, Units())
    if s then
        s.pulls[#s.pulls + 1] = p
        while #s.pulls > MAX_PULLS do table.remove(s.pulls, 1) end
    end
    Count(p.success == 1 and "R2 kill" or (p.success == "SEC" and "R2 end SEC" or "R2 wipe or reset"))
    pull = nil
    Lockouts("after a pull")
end
H.BOSS_KILL = function(id, name) Line("R2 BOSS_KILL id=%s name=%s", D(id), D(name)) end
H.INSTANCE_ENCOUNTER_ENGAGE_UNIT = function() Bosses("engage") end
H.CHAT_MSG_RAID_BOSS_EMOTE = function(text, who) Line("R2 boss emote %s: %s", D(who), D(text)) end
H.CHAT_MSG_RAID_BOSS_WHISPER = H.CHAT_MSG_RAID_BOSS_EMOTE
H.CHAT_MSG_MONSTER_YELL = function(text, who) if Active() then Line("R2 yell %s: %s", D(who), D(text)) end end
H.GROUP_ROSTER_UPDATE = function()
    if not Active() then return end
    Count("R3 roster update")
    if not P.rosterSeen then P.rosterSeen = true Instance("joined a raid") Roster("joined a raid") end
end
H.READY_CHECK = function(who, secs) Line("R3 READY_CHECK by=%s secs=%s", D(who), D(secs)) end
H.READY_CHECK_FINISHED = function() Line("R3 READY_CHECK_FINISHED") end
H.PARTY_LOOT_METHOD_CHANGED = function() Line("R3 loot method=%s", Call(GetLootMethod)) end
H.LOOT_OPENED = function() if Active() then LootWindow() end end
H.OPEN_MASTER_LOOT_LIST = function()
    Line("R4 OPEN_MASTER_LOOT_LIST")
    for i = 1, 40 do
        local c = Get(GetMasterLootCandidate, 1, i)
        if c then Line("  candidate %d: %s", i, D(c)) end
    end
end
H.START_LOOT_ROLL = function(rollID, secs)
    Line("R4 START_LOOT_ROLL id=%s secs=%s item=%s link=%s", D(rollID), D(secs), Call(GetLootRollItemInfo, rollID), Call(GetLootRollItemLink, rollID))
end
H.LOOT_ROLLS_COMPLETE = function(lootHandle) Line("R4 LOOT_ROLLS_COMPLETE %s", D(lootHandle)) end
H.PLAYER_DEAD = function() Line("R5 PLAYER_DEAD raidInstance=%s pull=%s", D(InRaidInstance()), pull and D(pull.name) or "-") end
H.PLAYER_REGEN_DISABLED = function() if Active() then Line("R5 combat on") end end
H.PLAYER_REGEN_ENABLED = function() if Active() then Line("R5 combat off dead=%d", DeadNow()) end end

frame:SetScript("OnEvent", function(_, event, ...)
    local args = { ... }
    local ok, err = pcall(function()
        Count(event)
        local h = H[event]
        if h then h(unpack(args)) end
    end)
    if not ok then Line("PROBE ERROR in %s: %s", event, Secret(err) and "SEC" or tostring(err)) end
end)
for e in pairs(H) do pcall(frame.RegisterEvent, frame, e) end

if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(1, function()
        local ok, err = pcall(Poll)
        if not ok then Line("PROBE ERROR in poll: %s", Secret(err) and "SEC" or tostring(err)) end
    end)
end

-- /wpraid: tallies and the last pulls | /wpraid log [n] | /wpraid clear
function P.Command(arg)
    local s = Store()
    if not s then return end
    local cmd, n = (arg or ""):match("^(%S*)%s*(%d*)")
    if cmd == "clear" then
        WarpathGlobal.raidProbe, store = nil, nil
        print("Warpath raid probe: cleared.")
        return
    end
    if cmd == "log" then
        n = tonumber(n) or 20
        for i = math.max(1, #s.log - n + 1), #s.log do print(s.log[i]) end
        return
    end
    local parts = {}
    for k, v in pairs(s.n) do parts[#parts + 1] = k .. " " .. v end
    table.sort(parts)
    print("Warpath raid probe (" .. BUILD .. ", " .. #s.log .. " lines, " .. #s.pulls .. " pulls): " .. table.concat(parts, ", "))
    for i = math.max(1, #s.pulls - 4), #s.pulls do
        local p = s.pulls[i]
        print(("  %s: %s, %s dead at end, %s deaths in the pull"):format(tostring(p.name), p.success == 1 and "kill" or "no kill",
            tostring(p.deadAtEnd), tostring(p.deaths)))
    end
    print("  /wpraid log [n] | clear")
end
SLASH_WARPATHRAID1 = "/wpraid"
SlashCmdList.WARPATHRAID = function(arg) P.Command(arg) end
