-- Warpath: Deeds (3.9.0)
-- The PvE side of a night, recorded for the Dungeons tab, campaign pages,
-- My Travels and the replay: dungeon runs and their bosses, level ups,
-- gear you kept on, loot rolls, quests turned in, creatures slain and gold
-- looted, per zone.
--
-- What the client allows (deed probe, Joe's Scholomance run, test8):
--   * GetInstanceInfo names the dungeon; ENCOUNTER_END names each boss and
--     says whether it died. BOSS_KILL never fired.
--   * PARTY_KILL fires for every kill, but killer and victim are both hidden
--     for creatures. So inside a dungeon only the group's kills are counted.
--     Outdoors a creature is yours when its XP line names it.
--   * Chat is hidden only during combat; loot and money lines come through
--     once it ends. Every chat read goes through Secret first.
--   * C_LootHistory lists every roll of every drop (player, need or greed,
--     number, winner).
--
-- Saved, per character:
--   db.deeds   timed list, oldest first, at most DEEDS_KEEP:
--              { t, k, z, ... } with k = "run" | "boss" | "lvl" | "gear" |
--              "roll" | "quest". z is the zone you were in; for a dungeon
--              the zone of its entrance (the last zone outside).
--   db.zstat   [mapID] = { mobs, xp, gold, quests, lvls, runs, first, last,
--              foes = { [creature] = n } (top FOES_KEEP) }
--   db.campaign.pve = { mobs, quests, gold, runs, lvls }   the open campaign's
--              counters (its deeds are the db.deeds between start and stop)
-- Saved account-wide, so the Dungeons tab can show every character
-- (as the BGs tab does): WarpathGlobal.dgChars[<"First-Last">] = {
--   class, dg = { [instanceID] = { name, runs, best, bestAt, bosses = { [name] = n },
--                 kills, deaths, first, last } },
--   rolls = { need = { n, sum, won }, greed = { n, sum, won },
--             best = { roll, item, t, kind }, cruel = { roll, beat, item, t, kind } },
--   mates = { [name] = { n, class, last } }      party members at the end of a run
--   loot  = { [itemID] = { dg, t } }             items you won in a run
--   kept  = { { t, item, q, slot, dg } ... }     gear from a dungeon you kept on, newest last
--   notes = { fast, long, hard = { t, dg, len, deaths } } }
-- Nothing here is sent to anyone.
local ADDON, ns = ...
local Secret = ns.Secret

local DEEDS_KEEP, FOES_KEEP, LOOT_KEEP, SEEN_KEEP = 3000, 10, 300, 200
local GEAR_HOLD = 30 * 60        -- played seconds a new piece must stay on
local PEEK = 10 * 60             -- a run under this with no boss is a peek
local SKIP_SLOT = { [0] = true, [4] = true, [19] = true, [20] = true, [21] = true, [22] = true, [23] = true }

local db, gdb
local Deeds = {}
ns.Deeds = Deeds

local run                        -- the open run (db.run, kept across /reload)
local outside                    -- the last zone outside an instance
local money, moneyUntil = nil, 0 -- loot money: PLAYER_MONEY right after a loot line
local looting = false
local clock0                     -- GetTime() when the played clock last ticked
local seen = {}                  -- loot drops already counted (this session)

local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
end
local function Str(v) return type(v) == "string" and not Secret(v) and v or nil end

---------------------------------------------------------------- storage

local function Bind()
    db, gdb = ns.db, ns.gdb
    if not db then return end
    db.deeds = db.deeds or {}
    db.zstat = db.zstat or {}
    db.deedClock = db.deedClock or 0
    db.rollSeen = db.rollSeen or {}
    for _, k in ipairs(db.rollSeen) do seen[k] = true end
    run = db.run
end
ns.OnBind(Bind)

-- This character's dungeon record, account-wide.
local function Rec()
    local key = ns.myFull or ns.myName
    if not (gdb and key) then return nil end
    gdb.dgChars = type(gdb.dgChars) == "table" and gdb.dgChars or {}
    local r = gdb.dgChars[key]
    if type(r) ~= "table" then r = {} gdb.dgChars[key] = r end
    r.dg, r.mates, r.loot, r.kept, r.notes = r.dg or {}, r.mates or {}, r.loot or {}, r.kept or {}, r.notes or {}
    r.rolls = r.rolls or { need = { n = 0, sum = 0, won = 0 }, greed = { n = 0, sum = 0, won = 0 } }
    local ok, _, class = pcall(UnitClass, "player")
    if ok and type(class) == "string" then r.class = class end
    return r
end
Deeds.Rec = Rec

local function Zone(mapID)
    if not mapID then return nil end
    local z = db.zstat[mapID]
    if not z then
        z = { mobs = 0, xp = 0, gold = 0, quests = 0, lvls = 0, runs = 0, first = time(), foes = {} }
        db.zstat[mapID] = z
    end
    z.last = time()
    return z
end

local function Pve()
    local c = db.campaign
    if not c then return nil end
    c.pve = c.pve or { mobs = 0, quests = 0, gold = 0, runs = 0, lvls = 0 }
    return c.pve
end

local function Add(field, n, mapID)
    n = n or 1
    local z = Zone(mapID or outside)
    if z then z[field] = (z[field] or 0) + n end
    local p = Pve()
    if p and p[field] then p[field] = p[field] + n end
end

local function Deed(d)
    d.t = d.t or time()
    d.z = d.z or outside
    local list = db.deeds
    list[#list + 1] = d
    while #list > DEEDS_KEEP do table.remove(list, 1) end
    if ns.Deeds.OnDeed then pcall(ns.Deeds.OnDeed, d) end
    return d
end

-- Keep the FOES_KEEP most slain; a new name pushes out the least.
local function Foe(z, name)
    local foes = z.foes
    if foes[name] then foes[name] = foes[name] + 1 return end
    local n, low, lowName = 0, math.huge, nil
    for k, v in pairs(foes) do
        n = n + 1
        if v < low then low, lowName = v, k end
    end
    if n >= FOES_KEEP then
        if low > 1 then return end
        foes[lowName] = nil
    end
    foes[name] = 1
end

---------------------------------------------------------------- where

local function Instance()
    local ok, name, kind, diff, diffName, _, _, _, id = pcall(GetInstanceInfo)
    if not ok or Secret(kind) or Secret(id) then return nil end
    if kind == "party" or kind == "raid" then
        return { kind = kind, id = id, name = Str(name) or "?", diff = Str(diffName) }
    end
end

local function Outdoor()
    local mapID = C_Map and Get(C_Map.GetBestMapForUnit, "player")
    if type(mapID) == "number" then outside = mapID end
end

---------------------------------------------------------------- runs

local function Mates()
    local list = {}
    for i = 1, 4 do
        local name = Get(UnitName, "party" .. i)
        if type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT then
            local _, class = pcall(UnitClass, "party" .. i)
            list[#list + 1] = { name = name, class = (not Secret(class)) and class or nil }
        end
    end
    return list
end

local function CloseRun()
    local r = run
    if not r then return end
    run, db.run = nil, nil
    r.stop = r.away and (r.seen or r.t) or time()   -- logged out inside: the last time seen there
    r.away, r.seen = nil, nil
    local len = r.stop - r.t
    local bosses = #r.bosses
    r.kind = bosses == 0 and len < PEEK and "peek" or "run"
    local R = Rec()
    if not R then return end
    local d = R.dg[r.id]
    if not d then
        d = { name = r.name, runs = 0, kills = 0, deaths = 0, bosses = {}, first = r.t }
        R.dg[r.id] = d
    end
    d.name, d.last = r.name, r.t
    d.kills, d.deaths = d.kills + r.kills, d.deaths + r.deaths
    for _, b in ipairs(r.bosses) do d.bosses[b.name] = (d.bosses[b.name] or 0) + 1 end
    if r.kind == "run" then
        d.runs = d.runs + 1
        if bosses > 0 and (not d.best or len < d.best) then d.best, d.bestAt = len, r.t end
        Add("runs", 1, r.z)
        for _, m in ipairs(Mates()) do
            local e = R.mates[m.name] or { n = 0 }
            e.n, e.class, e.last = e.n + 1, m.class or e.class, r.t
            R.mates[m.name] = e
        end
        -- runs of note: fastest (with a boss), longest, hardest (most falls)
        local note = { t = r.t, dg = r.id, len = len, deaths = r.deaths }
        local N = R.notes
        if bosses > 0 and (not N.fast or len < N.fast.len) then N.fast = note end
        if not N.long or len > N.long.len then N.long = note end
        if r.deaths > 0 and (not N.hard or r.deaths > N.hard.deaths) then N.hard = note end
    end
    -- the run's deed was written at the door; fill it in now
    local deed
    for i = #db.deeds, 1, -1 do
        local d2 = db.deeds[i]
        if d2.k == "run" and d2.t == r.t then deed = d2 break end
        if d2.t < r.t then break end
    end
    if deed then
        deed.stop, deed.kind, deed.kills, deed.deaths = r.stop, r.kind, r.kills, r.deaths
        deed.bosses = bosses
        deed.last = bosses > 0 and r.bosses[bosses].name or nil
    end
end

local function OpenRun(inst)
    if run and run.id == inst.id then return end
    if run then CloseRun() end
    run = { t = time(), id = inst.id, name = inst.name, diff = inst.diff, z = outside,
        bosses = {}, kills = 0, deaths = 0 }
    Deed({ k = "run", t = run.t, z = outside, dg = inst.id, name = inst.name, diff = inst.diff })
    db.run = run
end

local function Where()
    local inst = Instance()
    if inst then OpenRun(inst)
    else
        if run then CloseRun() end
        Outdoor()
    end
end

---------------------------------------------------------------- gear

local equipped = {}   -- slot -> { id, ilvl, q }
local pending = {}    -- slot -> { id, link, ilvl, q, old, at }

local function Piece(slot)
    local link = Get(GetInventoryItemLink, "player", slot)
    local id = Get(GetInventoryItemID, "player", slot)
    if not id then return nil end
    local ilvl = C_Item and link and Get(C_Item.GetDetailedItemLevelInfo, link)
    local q = C_Item and Get(C_Item.GetItemQualityByID, id)
    local cls, sub = select(7, pcall(GetItemInfoInstant, id))
    return { id = id, link = Str(link), ilvl = tonumber(ilvl) or 0, q = tonumber(q) or 0,
        pole = (cls == 2 and sub == 20) or nil }
end

local function Better(new, old)
    if not old then return new.q >= 2 end   -- an empty slot filled: green or better
    if new.ilvl ~= old.ilvl then return new.ilvl > old.ilvl end
    return new.q > old.q
end

local function Snapshot()
    for slot = 1, 19 do equipped[slot] = Piece(slot) end
end

local function OnEquip(slot)
    if type(slot) ~= "number" or SKIP_SLOT[slot] then return end
    local new, old = Piece(slot), equipped[slot]
    equipped[slot] = new
    local p = pending[slot]
    if p and not (new and new.id == p.id) then pending[slot] = nil end
    if not new or new.pole or (old and old.id == new.id) then return end
    if Better(new, old) then
        pending[slot] = { id = new.id, link = new.link, ilvl = new.ilvl, q = new.q,
            old = old and old.link, oldIlvl = old and old.ilvl, at = db.deedClock, t = time(), z = outside }
    end
end

local function CheckGear()
    for slot, p in pairs(pending) do
        local now = equipped[slot]
        if not now or now.id ~= p.id then
            pending[slot] = nil
        elseif db.deedClock - p.at >= GEAR_HOLD then
            pending[slot] = nil
            local R = Rec()
            local src = R and R.loot[p.id]
            if src and R then
                R.kept[#R.kept + 1] = { t = p.t, item = p.link, q = p.q, slot = slot, dg = src.dg }
                while #R.kept > 20 do table.remove(R.kept, 1) end
            end
            Deed({ k = "gear", t = p.t, z = p.z, slot = slot, item = p.link, id = p.id, ilvl = p.ilvl,
                q = p.q, old = p.old, oldIlvl = p.oldIlvl, dg = src and src.dg })
        end
    end
end

---------------------------------------------------------------- loot rolls

local NEED = { [0] = "need", [1] = "need", [3] = "greed" }

local function Remember(key)
    seen[key] = true
    local list = db.rollSeen
    list[#list + 1] = key
    while #list > SEEN_KEEP do seen[table.remove(list, 1)] = nil end
end

local function OnDrop(encounterID, key)
    local H = C_LootHistory
    if not (H and H.GetSortedInfoForDrop) or Secret(encounterID) or Secret(key) then return end
    if type(encounterID) ~= "number" or type(key) ~= "number" then return end
    local tag = encounterID .. ":" .. key
    if seen[tag] then return end
    local ok, drop = pcall(H.GetSortedInfoForDrop, encounterID, key)
    if not ok or type(drop) ~= "table" or Secret(drop) then return end
    if not drop.winner and not drop.allPassed then return end   -- still rolling
    Remember(tag)
    local mine, top
    for _, r in ipairs(drop.rollInfos or {}) do
        if type(r) == "table" then
            if r.isSelf then mine = r end
            if r.isWinner then top = r end
        end
    end
    if not mine or type(mine.roll) ~= "number" then return end
    local kind = NEED[mine.state]
    local R = Rec()
    if not kind or not R then return end
    local item = Str(drop.itemHyperlink)
    local bucket = R.rolls[kind]
    bucket.n, bucket.sum = bucket.n + 1, bucket.sum + mine.roll
    local won = mine.isWinner and true or false
    if won then
        bucket.won = bucket.won + 1
        local best = R.rolls.best
        if not best or mine.roll > best.roll then
            R.rolls.best = { roll = mine.roll, item = item, t = time(), kind = kind }
        end
        local id = item and tonumber(item:match("item:(%d+)"))
        if id and run then
            R.loot[id] = { dg = run.id, t = time() }
            local n = 0
            for _ in pairs(R.loot) do n = n + 1 end
            if n > LOOT_KEEP then
                local oldK, oldT = nil, math.huge
                for k, v in pairs(R.loot) do if v.t < oldT then oldK, oldT = k, v.t end end
                R.loot[oldK] = nil
            end
        end
        Deed({ k = "roll", item = item, id = id, roll = mine.roll, kind = kind, dg = run and run.id })
    elseif top and type(top.roll) == "number" then
        local cruel = R.rolls.cruel
        if not cruel or mine.roll > cruel.roll then
            R.rolls.cruel = { roll = mine.roll, beat = top.roll, item = item, t = time(), kind = kind }
        end
    end
end

---------------------------------------------------------------- creatures and coin

-- "%s dies, you gain %d experience." up to the number, as a pattern
local function XPPattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local head = fmt:match("^(.-%%d)")
    if not head then return nil end
    head = head:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    head = head:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    head = head:gsub("\1", "(.+)"):gsub("\2", "(%%d+)")
    return "^" .. head
end
local XP_KILL

local function OnXP(text)
    text = Str(text)
    XP_KILL = XP_KILL or XPPattern(COMBATLOG_XPGAIN_FIRSTPERSON)
    if not text or not XP_KILL or run then return end
    local name, xp = text:match(XP_KILL)
    if not name then return end
    local z = Zone(outside)
    Add("mobs", 1)
    if z then
        z.xp = z.xp + (tonumber(xp) or 0)
        Foe(z, name)
    end
end

local function OnMoney()
    local now = Get(GetMoney)
    if not now then return end
    local was = money
    money = now
    if not was or now <= was then return end
    if looting or GetTime() <= moneyUntil then Add("gold", now - was, run and run.z) end
end

---------------------------------------------------------------- quests and levels

local function OnQuest(questID, xp, coin)
    if Secret(questID) then return end
    local title = C_QuestLog and Str(Get(C_QuestLog.GetTitleForQuestID, questID))
    Add("quests", 1)
    Deed({ k = "quest", id = questID, name = title })
end

local function OnLevel(level)
    if Secret(level) then return end
    Add("lvls", 1)
    Deed({ k = "lvl", lvl = level })
end

---------------------------------------------------------------- events

local frame = CreateFrame("Frame")
local EVENTS = {
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_END", "PARTY_KILL", "PLAYER_DEAD",
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONEY", "PLAYER_MONEY", "LOOT_OPENED", "LOOT_CLOSED",
    "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED", "LOOT_HISTORY_UPDATE_DROP", "QUEST_TURNED_IN",
}
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end

local HANDLERS = {
    PLAYER_ENTERING_WORLD = function(login, reload)
        -- a run left open by logging out inside ends where it was last seen,
        -- unless this is a /reload in the same dungeon
        if run and login and not reload then run.away = true end
        Where()
        if run then run.away = nil end
        money = Get(GetMoney)
        Snapshot()
    end,
    ZONE_CHANGED_NEW_AREA = Where,
    ENCOUNTER_END = function(id, name, _, _, success)
        if not run or Secret(success) or success ~= 1 then return end
        name = Str(name)
        if not name then return end
        local list = run.bosses
        list[#list + 1] = { name = name, t = time() }
        Deed({ k = "boss", z = run.z, dg = run.id, name = name, enc = (not Secret(id)) and id or nil })
    end,
    PARTY_KILL = function()
        if run then run.kills = run.kills + 1 end
    end,
    PLAYER_DEAD = function()
        if run then run.deaths = run.deaths + 1 end
    end,
    CHAT_MSG_COMBAT_XP_GAIN = OnXP,
    CHAT_MSG_MONEY = function() moneyUntil = GetTime() + 2 end,
    PLAYER_MONEY = OnMoney,
    LOOT_OPENED = function() looting = true end,
    LOOT_CLOSED = function() looting = false moneyUntil = GetTime() + 1 end,
    PLAYER_LEVEL_UP = OnLevel,
    PLAYER_EQUIPMENT_CHANGED = OnEquip,
    LOOT_HISTORY_UPDATE_DROP = OnDrop,
    QUEST_TURNED_IN = OnQuest,
}

frame:SetScript("OnEvent", function(_, event, ...)
    if not db then return end
    local fn = HANDLERS[event]
    if fn then
        local ok, err = pcall(fn, ...)
        if not ok and ns.Debug then ns.Debug("Deeds " .. event .. ": " .. tostring(err)) end
    end
end)

-- The played clock (for "kept on for half an hour") and the gear check.
C_Timer.NewTicker(10, function()
    if not db then return end
    local now = GetTime()
    if clock0 then db.deedClock = db.deedClock + math.min(60, now - clock0) end
    clock0 = now
    if run then run.seen = time() end
    pcall(CheckGear)
end)

---------------------------------------------------------------- reading

-- Deeds between two times (inclusive), oldest first. For campaigns and the replay.
function Deeds.Between(t0, t1)
    local out = {}
    for _, d in ipairs(db and db.deeds or {}) do
        if d.t >= t0 and d.t <= t1 then out[#out + 1] = d end
    end
    return out
end

function Deeds.Any(t0, t1)
    for _, d in ipairs(db and db.deeds or {}) do
        if d.t >= t0 and d.t <= t1 then return true end
    end
    return false
end

-- Average of your rolls of one kind ("need" or "greed"), or nil.
function Deeds.Average(kind)
    local R = Rec()
    local b = R and R.rolls[kind]
    if b and b.n > 0 then return b.sum / b.n end
end

-- for tests
Deeds._CloseRun, Deeds._CheckGear = CloseRun, CheckGear
