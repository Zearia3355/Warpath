-- Warpath: DeedProbe (3.9.0 notable events, phase 0; test builds only)
-- Writes down what the client lets an addon read about the PvE side of a
-- night, so the deeds recorder (dungeon runs, bosses, creature kills, level
-- ups, gear, loot rolls) is designed on facts. Questions it answers:
--   1. Do ENCOUNTER_START/END and BOSS_KILL fire for each boss in a dungeon?
--   2. Does PARTY_KILL fire inside a dungeon, and is the killer readable
--      (the victim is expected hidden)?
--   3. Is chat text (XP, loot, money, system) hidden inside a dungeon?
--   4. Does C_LootHistory list a group roll's rolls (need/greed, number, winner)?
--   5. Item level and quality of what you equip.
-- Rules (as BgProbe): every read under pcall, nothing hidden is compared,
-- printed or joined; it's written as SEC. One saved key,
-- WarpathGlobal.deedProbe, which Warpath ignores. It sends nothing.
local ADDON, ns = ...

-- Test builds only (3.9.0): a release build ("3.9.0", no "-") loads none of this.
if not (type(ns.VERSION) == "string" and ns.VERSION:find("-", 1, true)) then return end

local BUILD = "deedprobe1"
local MAX_LINES = 1500
local Secret = ns.Secret

local P = {}
ns.DeedProbe = P
local store
local tally = {}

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

-- first result of fn(...), or nil if fn is missing or errors
local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok then return v end
end

local function Store()
    if store then return store end
    if type(WarpathGlobal) ~= "table" then return nil end
    local s = WarpathGlobal.deedProbe
    if type(s) ~= "table" or s.v ~= BUILD then s = { v = BUILD, log = {}, tally = {} } WarpathGlobal.deedProbe = s end
    store = s
    tally = s.tally
    return s
end

local function Where()
    local ok, inside, kind = pcall(IsInInstance)
    local map = C_Map and Get(C_Map.GetBestMapForUnit, "player")
    local lock = C_ChatInfo and Get(C_ChatInfo.InChatMessagingLockdown)
    return ("%s map=%s inst=%s lock=%s"):format(date("%H:%M:%S"), D(map), ok and (D(inside) .. "/" .. D(kind)) or "ERR", D(lock))
end

local function Line(fmt, ...)
    local s = Store()
    if not s then return end
    local ok, text = pcall(string.format, fmt, ...)
    s.log[#s.log + 1] = Where() .. " | " .. (ok and text or ("FORMAT " .. tostring(fmt)))
    while #s.log > MAX_LINES do table.remove(s.log, 1) end
end
local function Count(key) local s = Store() if s then s.tally[key] = (s.tally[key] or 0) + 1 end end

local function InstanceLine(why)
    Line("%s: GetInstanceInfo=%s | combatlog restricted=%s", why, Call(GetInstanceInfo),
        Call(C_CombatLog and C_CombatLog.IsCombatLogRestricted))
end

local function Slot(slot)
    local link = Get(GetInventoryItemLink, "player", slot)
    local id = Get(GetInventoryItemID, "player", slot)
    local ilvl = (link and not Secret(link) and C_Item and C_Item.GetDetailedItemLevelInfo) and Call(C_Item.GetDetailedItemLevelInfo, link) or "-"
    local q = (id and not Secret(id) and C_Item and C_Item.GetItemQualityByID) and Call(C_Item.GetItemQualityByID, id) or "-"
    local cur = "-"
    if ItemLocation and ItemLocation.CreateFromEquipmentSlot and C_Item and C_Item.GetCurrentItemLevel then
        local okL, loc = pcall(ItemLocation.CreateFromEquipmentSlot, ItemLocation, slot)
        if okL and loc then cur = Call(C_Item.GetCurrentItemLevel, loc) end
    end
    return ("link=%s id=%s ilvl=%s cur=%s q=%s"):format(D(link), D(id), ilvl, cur, q)
end

local function LootHistory(why)
    local H = C_LootHistory
    if not H then Line("%s: C_LootHistory missing", why) return end
    local ok, infos = pcall(H.GetAllEncounterInfos)
    Line("%s: encounters=%s", why, ok and D(infos) or "ERR")
    if not ok or type(infos) ~= "table" or Secret(infos) then return end
    for i = math.max(1, #infos - 2), #infos do
        local e = infos[i]
        local id = type(e) == "table" and not Secret(e.encounterID) and e.encounterID
        if id then
            local okD, drops = pcall(H.GetSortedDropsForEncounter, id)
            if not okD or type(drops) ~= "table" or Secret(drops) then
                Line("  drops for %s: %s", tostring(id), okD and D(drops) or "ERR")
            else
                for j, drop in ipairs(drops) do
                    local rolls = type(drop) == "table" and drop.rollInfos
                    Line("  drop %s.%d: %s", tostring(id), j, D(drop))
                    if type(rolls) == "table" and not Secret(rolls) then
                        for k, r in ipairs(rolls) do Line("    roll %d: %s", k, D(r)) end
                    end
                end
            end
        end
    end
end

local money
local EVENTS = {
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_START", "ENCOUNTER_END", "BOSS_KILL",
    "PARTY_KILL", "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "PLAYER_LEVEL_UP",
    "PLAYER_EQUIPMENT_CHANGED", "START_LOOT_ROLL", "LOOT_ROLLS_COMPLETE", "CONFIRM_LOOT_ROLL",
    "LOOT_HISTORY_UPDATE_DROP", "LOOT_HISTORY_UPDATE_ENCOUNTER", "QUEST_TURNED_IN", "PLAYER_MONEY",
    "UPDATE_INSTANCE_INFO", "GROUP_ROSTER_UPDATE",
}
local frame = CreateFrame("Frame")
frame:SetScript("OnEvent", function(_, event, ...)
    local ok, err = pcall(function(...)
        if not Store() then return end
        Count(event)
        local a = { ... }
        if event == "PLAYER_ENTERING_WORLD" or event == "ZONE_CHANGED_NEW_AREA" then
            InstanceLine(event)
            if event == "PLAYER_ENTERING_WORLD" then money = Get(GetMoney) end
        elseif event == "PARTY_KILL" then
            local me = Get(UnitGUID, "player")
            local mine = "?"
            if not Secret(a[1]) and not Secret(me) then mine = tostring(a[1] == me) end
            local cls = Call(UnitClassification, "target")
            Line("PARTY_KILL killer=%s victim=%s mine=%s target class=%s", D(a[1]), D(a[2]), mine, cls)
            if mine == "true" then Count("PARTY_KILL mine") end
        elseif event == "PLAYER_EQUIPMENT_CHANGED" then
            Line("EQUIP slot=%s has=%s %s", D(a[1]), D(a[2]), Slot(a[1]))
        elseif event == "PLAYER_MONEY" then
            local now = Get(GetMoney)
            Line("MONEY %s -> %s", D(money), D(now))
            money = now
        elseif event == "START_LOOT_ROLL" then
            local id = a[1]
            local info = (GetLootRollItemInfo and not Secret(id)) and Call(GetLootRollItemInfo, id) or "-"
            Line("START_LOOT_ROLL %s | item %s", D(a), info)
        elseif event == "LOOT_ROLLS_COMPLETE" or event:find("^LOOT_HISTORY") then
            Line("%s %s", event, D(a))
            LootHistory(event)
        elseif event == "ENCOUNTER_END" or event == "BOSS_KILL" or event == "ENCOUNTER_START" then
            Line("%s %s", event, D(a))
            InstanceLine("  at " .. event)
        elseif event == "GROUP_ROSTER_UPDATE" then
            local n = Get(GetNumGroupMembers)
            local names = {}
            for i = 1, 4 do
                local okN, nm = pcall(UnitName, "party" .. i)
                if okN and nm then names[#names + 1] = Secret(nm) and "SEC" or nm end
            end
            Line("GROUP n=%s party=%s", D(n), table.concat(names, ","))
        else
            -- chat lines and the rest: is the text readable here?
            Line("%s %s", event, D(a[1]))
        end
    end, ...)
    if not ok then Line("PROBE ERROR in %s: %s", event, Secret(err) and "SEC" or tostring(err)) end
end)
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end

-- /warpath deedprobe [log n | clear]
function P.Command(arg)
    local s = Store()
    if not s then return end
    local cmd, n = (arg or ""):match("^(%S*)%s*(%d*)")
    if cmd == "clear" then
        WarpathGlobal.deedProbe, store = nil, nil
        print(ns.C.GOLD .. "Warpath|r deedprobe: cleared.")
        return
    end
    if cmd == "log" then
        n = tonumber(n) or 20
        for i = math.max(1, #s.log - n + 1), #s.log do print(s.log[i]) end
        return
    end
    local parts = {}
    for k, v in pairs(s.tally) do parts[#parts + 1] = k .. " " .. v end
    table.sort(parts)
    print(ns.C.GOLD .. "Warpath deed probe|r (" .. BUILD .. ", " .. #s.log .. " lines): " .. table.concat(parts, ", "))
    print("  /warpath deedprobe log [n] | clear")
end
