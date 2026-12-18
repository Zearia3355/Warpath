-- Warpath: LifeProbe (3.10 life recorder, step 1; probe builds only)
-- Writes down what the client lets an addon read about how a character's
-- time is spent, so the life recorder (Life.lua) keeps only what is real.
-- Questions (chronicle-life/recorder-brief.md):
--   1. /played: do RequestTimePlayed and TIME_PLAYED_MSG work, and can the
--      chat line be kept from showing?
--   2. Lifetime honourable kills, completed quests, professions and skill,
--      reputations: readable?
--   3. Deaths by falling, drowning, fatigue or lava: does the combat log give
--      environmental damage on you (and is it hidden, like PARTY_KILL)?
--   4. Idle: no movement and no action for 5 minutes, beside UnitIsAFK.
--   5. Group facts outside instances: names, classes, guilds of party/raid.
--   6. Fishing, duels and resting (inn or city).
--   7. (extra) A land's level range (C_Map.GetMapLevels), for "time in lands
--      far below you".
-- Rules (as DeedProbe): every read under pcall; a hidden value is written as
-- SEC and never compared, printed or joined. One saved key,
-- WarpathGlobal.lifeProbe, which Warpath ignores. It sends nothing. Its own
-- command, /wplife, so it is two lines to take out (this file and its .toc
-- line) before 3.10 ships.
local ADDON, ns = ...

local BUILD = "lifeprobe1"
local MAX_LINES = 1500
local STILL = 5 * 60
local Secret = ns.Secret or function(v) return issecretvalue and issecretvalue(v) end

local P = {}
ns.LifeProbe = P
local store

local function Desc(v, depth)
    if Secret(v) then return "SEC" end
    local t = type(v)
    if t == "string" then return '"' .. v:gsub("|", "||"):sub(1, 120) .. '"' end
    if t ~= "table" then return tostring(v) end
    depth = depth or 0
    if depth >= 3 then return "{..}" end
    local parts, n = {}, 0
    for k, x in pairs(v) do
        n = n + 1
        if n > 30 then parts[#parts + 1] = "..." break end
        parts[#parts + 1] = (Secret(k) and "SEC" or tostring(k)) .. "=" .. Desc(x, depth + 1)
    end
    return "{" .. table.concat(parts, " ") .. "}"
end
local function D(v)
    local ok, s = pcall(Desc, v)
    s = ok and s or "ERR(desc)"
    if #s > 600 then s = s:sub(1, 597) .. "..." end
    return s
end
local function Call(fn, ...)
    if type(fn) ~= "function" then return "missing" end
    local r = { pcall(fn, ...) }
    if not r[1] then return "ERR " .. (Secret(r[2]) and "SEC" or tostring(r[2])) end
    local out = {}
    for i = 2, #r do out[#out + 1] = D(r[i]) end
    return table.concat(out, ", ")
end
local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
end

local function Me()
    local ok, n = pcall(UnitName, "player")
    return ok and not Secret(n) and n or "?"
end

local function Store()
    if store then return store end
    if type(WarpathGlobal) ~= "table" then return nil end
    local s = WarpathGlobal.lifeProbe
    if type(s) ~= "table" or s.v ~= BUILD then s = { v = BUILD, log = {}, tally = {}, chars = {} } WarpathGlobal.lifeProbe = s end
    store = s
    return s
end

local function Where()
    local ok, inside, kind = pcall(IsInInstance)
    local map = C_Map and Get(C_Map.GetBestMapForUnit, "player")
    return ("%s %s map=%s inst=%s rest=%s afk=%s"):format(date("%H:%M:%S"), Me(), D(map),
        ok and (D(inside) .. "/" .. D(kind)) or "ERR", Call(IsResting), Call(UnitIsAFK, "player"))
end

local function Line(fmt, ...)
    local s = Store()
    if not s then return end
    local ok, text = pcall(string.format, fmt, ...)
    s.log[#s.log + 1] = Where() .. " | " .. (ok and text or ("FORMAT " .. tostring(fmt)))
    while #s.log > MAX_LINES do table.remove(s.log, 1) end
end
local function Count(key) local s = Store() if s then s.tally[key] = (s.tally[key] or 0) + 1 end end
local function Char()
    local s = Store()
    if not s then return {} end
    local c = s.chars[Me()] or {}
    s.chars[Me()] = c
    return c
end

---------------------------------------------------------------- 1. /played

-- The chat line comes from ChatFrame_DisplayTimePlayed (FrameXML). While our
-- own request is out, that one function is swapped for a silent one and put
-- back as soon as the answer comes (or after 5 s).
local asking, saved
local function Restore()
    if saved and ChatFrame_DisplayTimePlayed == P.Quiet then ChatFrame_DisplayTimePlayed = saved end
    saved, asking = nil, nil
end
function P.Quiet() Count("played line hidden") end
function P.AskPlayed(quiet)
    if type(RequestTimePlayed) ~= "function" then Line("Q1 RequestTimePlayed missing") return end
    asking = true
    if quiet and type(ChatFrame_DisplayTimePlayed) == "function" then
        saved = ChatFrame_DisplayTimePlayed
        ChatFrame_DisplayTimePlayed = P.Quiet
    end
    Line("Q1 asking /played (quiet=%s, DisplayTimePlayed=%s)", tostring(quiet), type(saved or ChatFrame_DisplayTimePlayed))
    local ok, err = pcall(RequestTimePlayed)
    if not ok then Line("Q1 RequestTimePlayed ERR %s", Secret(err) and "SEC" or tostring(err)) Restore() return end
    if C_Timer then C_Timer.After(5, function() if asking then Line("Q1 no TIME_PLAYED_MSG in 5 s") Restore() end end) end
end

---------------------------------------------------------------- 2. lifetime

local function Lifetime()
    local c = Char()
    Line("Q2 GetPVPLifetimeStats=%s", Call(GetPVPLifetimeStats))
    Line("Q2 level=%s max=%s xp=%s/%s rested=%s money=%s", Call(UnitLevel, "player"), Call(GetMaxPlayerLevel),
        Call(UnitXP, "player"), Call(UnitXPMax, "player"), Call(GetXPExhaustion), Call(GetMoney))
    -- completed quests: whichever API this client has
    local n
    if C_QuestLog and type(C_QuestLog.GetAllCompletedQuestIDs) == "function" then
        local ids = Get(C_QuestLog.GetAllCompletedQuestIDs)
        n = type(ids) == "table" and #ids or nil
        Line("Q2 C_QuestLog.GetAllCompletedQuestIDs -> %s", n and (n .. " ids") or D(ids))
    end
    if type(GetQuestsCompleted) == "function" then
        local t = Get(GetQuestsCompleted)
        local k = 0
        if type(t) == "table" then for _ in pairs(t) do k = k + 1 end end
        Line("Q2 GetQuestsCompleted -> %s", type(t) == "table" and (k .. " quests") or D(t))
        n = n or (type(t) == "table" and k or nil)
    end
    Line("Q2 QueryQuestsCompleted=%s GetNumQuestLogEntries=%s", type(QueryQuestsCompleted), Call(GetNumQuestLogEntries))
    c.quests = n
    -- professions and skills
    local sk = Get(GetNumSkillLines)
    local skills = {}
    Line("Q2 GetNumSkillLines=%s", D(sk))
    for i = 1, math.min(type(sk) == "number" and sk or 0, 40) do
        local okS, name, header, _, rank, _, _, maxRank = pcall(GetSkillLineInfo, i)
        if okS and not Secret(name) and not header and name then skills[#skills + 1] = ("%s %s/%s"):format(D(name), D(rank), D(maxRank)) end
    end
    Line("Q2 skills: %s", table.concat(skills, "; "))
    if type(GetProfessions) == "function" then Line("Q2 GetProfessions=%s", Call(GetProfessions)) end
    -- reputations
    local nf = Get(GetNumFactions)
    local reps = {}
    for i = 1, math.min(type(nf) == "number" and nf or 0, 60) do
        local okF, name, _, standing, _, _, value, _, _, header = pcall(GetFactionInfo, i)
        if okF and not Secret(name) and name and not header then reps[#reps + 1] = ("%s s%s v%s"):format(D(name), D(standing), D(value)) end
    end
    Line("Q2 GetNumFactions=%s: %s", D(nf), table.concat(reps, "; "))
    if C_Reputation then Line("Q2 C_Reputation.GetNumFactions=%s", Call(C_Reputation.GetNumFactions)) end
    Line("Q2 GetStatistic=%s GetNumCompletedAchievements=%s", type(GetStatistic), type(GetNumCompletedAchievements))
    c.at = time()
end

---------------------------------------------------------------- 3. deaths

local lastEnv, lastMirror
local function OnCombatLog()
    local r = { pcall(CombatLogGetCurrentEventInfo) }
    if not r[1] then Count("CLEU read ERR") return end
    Count("CLEU")
    local sub, dest = r[3], r[9]
    if Secret(sub) then Count("CLEU sub SEC") return end
    if sub ~= "ENVIRONMENTAL_DAMAGE" then return end
    Count("CLEU env")
    local me = Get(UnitGUID, "player")
    local mine = "?"
    if not Secret(dest) and me then mine = tostring(dest == me) end
    local kind, amount = r[13], r[14]
    Line("Q3 ENVIRONMENTAL_DAMAGE mine=%s type=%s amount=%s overkill=%s", mine, D(kind), D(amount), D(r[15]))
    if mine == "true" then lastEnv = { kind = D(kind), at = GetTime() } Count("env on me " .. D(kind)) end
end

---------------------------------------------------------------- 4. idle

local lastActive, lastPos, stillSaid = 0, nil, false
local function Active(why)
    local now = GetTime()
    if stillSaid then Line("Q4 active again after %ds still (by %s)", math.floor(now - lastActive), why) end
    lastActive, stillSaid = now, false
end
local function Watch()
    local s = Store()
    if not s then return end
    local x, y
    local map = C_Map and Get(C_Map.GetBestMapForUnit, "player")
    if map and C_Map.GetPlayerMapPosition then
        local pos = Get(C_Map.GetPlayerMapPosition, map, "player")
        if pos and pos.GetXY then
            local okP, a, b = pcall(pos.GetXY, pos)
            if okP and not Secret(a) then x, y = a, b end
        end
    end
    local speed = Get(GetUnitSpeed, "player")
    local key = x and ("%.4f %.4f"):format(x, y) or "?"
    if (speed and speed > 0) or (lastPos and key ~= lastPos) then Active("moving") end
    lastPos = key
    if lastActive == 0 then lastActive = GetTime() end
    if not stillSaid and GetTime() - lastActive >= STILL then
        stillSaid = true
        Count("still 5m")
        Line("Q4 still for 5 min: afk=%s", Call(UnitIsAFK, "player"))
    end
end

---------------------------------------------------------------- 5. groups

local function Group(why)
    local n = Get(GetNumGroupMembers)
    local raid = Get(IsInRaid)
    local inside = select(2, pcall(IsInInstance))
    local out = {}
    local units = {}
    if raid then for i = 1, math.min(type(n) == "number" and n or 0, 40) do units[#units + 1] = "raid" .. i end
    else for i = 1, 4 do units[#units + 1] = "party" .. i end end
    for _, u in ipairs(units) do
        local okN, name = pcall(UnitName, u)
        if okN and name then
            local _, _, class = pcall(UnitClass, u)
            local okG, guild = pcall(GetGuildInfo, u)
            out[#out + 1] = ("%s/%s/%s"):format(D(name), D(class), okG and D(guild) or "ERR")
            if Secret(name) then Count("group name SEC") else Count("group name ok") end
        end
    end
    Line("Q5 %s: inGroup=%s raid=%s n=%s inside=%s | %s", why, Call(IsInGroup), D(raid), D(n), D(inside), table.concat(out, ", "))
    if raid and type(GetRaidRosterInfo) == "function" then Line("Q5 GetRaidRosterInfo(1)=%s", Call(GetRaidRosterInfo, 1)) end
end

---------------------------------------------------------------- 6. fishing, duels, rest

local function DuelLine(text)
    if Secret(text) then Count("system SEC") return end
    if type(text) ~= "string" then return end
    local hit = false
    for _, g in ipairs({ "DUEL_WINNER_KNOCKOUT", "DUEL_WINNER_RETREAT" }) do
        local fmt = _G[g]
        if type(fmt) == "string" then
            local pat = fmt:gsub("%%%d?%$?s", "\001")
            pat = pat:gsub("([%(%)%.%+%-%*%?%[%]%^%$%%])", "%%%1")
            pat = "^" .. pat:gsub("\001", "(.+)") .. "$"
            local okM, a, b = pcall(string.match, text, pat)
            if okM and a then hit = true Line("Q6 duel line %s: winner=%s loser=%s", g, D(a), D(b)) Count("duel line") end
        end
    end
    if not hit and text:lower():find("duel") then Line("Q6 system line with 'duel': %s", D(text)) end
end

---------------------------------------------------------------- events

local EVENTS = {
    "PLAYER_ENTERING_WORLD", "TIME_PLAYED_MSG", "COMBAT_LOG_EVENT_UNFILTERED", "PLAYER_DEAD", "PLAYER_ALIVE",
    "PLAYER_UNGHOST", "MIRROR_TIMER_START", "PLAYER_FLAGS_CHANGED", "PLAYER_STARTED_MOVING", "PLAYER_TARGET_CHANGED",
    "UNIT_SPELLCAST_SENT", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_STOP", "GROUP_ROSTER_UPDATE",
    "DUEL_REQUESTED", "DUEL_FINISHED", "DUEL_INBOUNDS", "DUEL_OUTOFBOUNDS", "CHAT_MSG_SYSTEM", "PLAYER_UPDATE_RESTING",
    "ZONE_CHANGED_NEW_AREA", "SKILL_LINES_CHANGED", "QUEST_TURNED_IN",
}
local frame = CreateFrame("Frame")
local started
frame:SetScript("OnEvent", function(_, event, ...)
    local ok, err = pcall(function(...)
        if not Store() then return end
        if event ~= "COMBAT_LOG_EVENT_UNFILTERED" then Count(event) end
        local a = { ... }
        if event == "COMBAT_LOG_EVENT_UNFILTERED" then
            OnCombatLog()
        elseif event == "PLAYER_ENTERING_WORLD" then
            Line("restricted combat log=%s", Call(C_CombatLog and C_CombatLog.IsCombatLogRestricted))
            if not started then
                started = true
                if C_Timer then
                    C_Timer.After(15, function() pcall(P.AskPlayed, true) end)
                    C_Timer.After(20, function() pcall(Lifetime) pcall(Group, "login") pcall(P.Levels) end)
                    C_Timer.NewTicker(1, function() pcall(Watch) end)
                end
            end
        elseif event == "TIME_PLAYED_MSG" then
            local c = Char()
            c.total, c.level, c.playedAt = Get(function() return a[1] end), Get(function() return a[2] end), time()
            Line("Q1 TIME_PLAYED_MSG total=%s thisLevel=%s (ours=%s)", D(a[1]), D(a[2]), tostring(asking == true))
            if asking and C_Timer then C_Timer.After(0.5, Restore) elseif asking then Restore() end
        elseif event == "PLAYER_DEAD" then
            local env = lastEnv and GetTime() - lastEnv.at < 3 and lastEnv.kind or "none"
            local mir = lastMirror and GetTime() - lastMirror.at < 600 and lastMirror.kind or "none"
            Line("Q3 PLAYER_DEAD: env in last 3 s=%s mirror timer=%s falling=%s swimming=%s", env, mir,
                Call(IsFalling), Call(IsSwimming))
            if env ~= "none" then Count("death by " .. env) end
        elseif event == "MIRROR_TIMER_START" then
            lastMirror = { kind = D(a[1]), at = GetTime() }
            Line("Q3 MIRROR_TIMER_START %s", D(a))
        elseif event == "PLAYER_FLAGS_CHANGED" then
            Line("Q4 PLAYER_FLAGS_CHANGED %s afk=%s dnd=%s", D(a[1]), Call(UnitIsAFK, "player"), Call(UnitIsDND, "player"))
        elseif event == "PLAYER_STARTED_MOVING" or event == "PLAYER_TARGET_CHANGED" then
            Active(event)
        elseif event == "UNIT_SPELLCAST_SENT" then
            if a[1] == "player" then Active("cast") end
        elseif event == "UNIT_SPELLCAST_CHANNEL_START" or event == "UNIT_SPELLCAST_CHANNEL_STOP" then
            if a[1] ~= "player" then return end
            local id = a[3]
            local name = (GetSpellInfo and not Secret(id)) and Get(GetSpellInfo, id) or nil
            Line("Q6 %s spellID=%s name=%s", event, D(id), D(name))
            if type(name) == "string" and name:find("Fish") then Count("fishing " .. event) end
        elseif event == "GROUP_ROSTER_UPDATE" then
            Group(event)
        elseif event:find("^DUEL_") then
            Line("Q6 %s %s", event, D(a))
        elseif event == "CHAT_MSG_SYSTEM" then
            DuelLine(a[1])
        elseif event == "PLAYER_UPDATE_RESTING" then
            Line("Q6 PLAYER_UPDATE_RESTING resting=%s zone=%s", Call(IsResting), Call(GetRealZoneText))
        elseif event == "ZONE_CHANGED_NEW_AREA" then
            pcall(P.Levels)
        else
            Line("%s %s", event, D(a))
        end
    end, ...)
    if not ok then Line("PROBE ERROR in %s: %s", event, Secret(err) and "SEC" or tostring(err)) end
end)
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end

-- 7. the land's level range
function P.Levels()
    local map = C_Map and Get(C_Map.GetBestMapForUnit, "player")
    if not map then return end
    Line("Q7 GetMapLevels(%s)=%s", D(map), Call(C_Map.GetMapLevels, map))
end

-- /wplife [log n | played | loud | clear]
function P.Command(arg)
    local s = Store()
    if not s then return end
    local cmd, n = (arg or ""):match("^(%S*)%s*(%d*)")
    if cmd == "clear" then
        WarpathGlobal.lifeProbe, store = nil, nil
        print("|cffffd100Warpath|r lifeprobe: cleared.")
        return
    end
    if cmd == "played" or cmd == "loud" then P.AskPlayed(cmd == "played") return end
    if cmd == "log" then
        n = tonumber(n) or 20
        for i = math.max(1, #s.log - n + 1), #s.log do print(s.log[i]) end
        return
    end
    local parts = {}
    for k, v in pairs(s.tally) do parts[#parts + 1] = k .. " " .. v end
    table.sort(parts)
    print("|cffffd100Warpath life probe|r (" .. BUILD .. ", " .. #s.log .. " lines): " .. table.concat(parts, ", "))
    print("  /wplife log [n] | played | loud | clear")
end
SLASH_WARPATHLIFE1 = "/wplife"
SlashCmdList = SlashCmdList or {}
SlashCmdList.WARPATHLIFE = function(arg) pcall(P.Command, arg) end
