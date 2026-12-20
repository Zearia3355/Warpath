-- Warpath: Deeds (3.10.0)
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
--   class, dg = { [instanceID] = { name, runs, secs, best, bestAt, bosses = { [name] = n },
--                 kills, deaths, gold, first, last,
--                 log = { { t, len, bosses = { name... }, kills, deaths, gold,
--                           party = { { name, class, guild } },
--                           drops = { { item, q, boss, winner, wclass, wroll, wkind, roll, kind, all = { "name;class;roll;kind" } } } } } } },
--                 the last RUNS_KEEP runs, newest last (the dungeon's own page)
--   rolls = { need = { n, sum, won }, greed = { n, sum, won },
--             best = { roll, item, t, kind }, cruel = { roll, beat, item, t, kind } },
--   mates = { [name] = { n, class, guild, last } }   party members when a run with a boss ends
--   loot  = { [itemID] = { dg, t, boss, roll, kind, rivals = { { name, class, roll, kind } } } }
--                                                items you won in a run, and the roll that won them
--   kept  = { { t, item, q, slot, dg, boss, roll, kind, rivals } ... }
--                                                gear won in a dungeon you kept on, newest last
--   notes = { fast, long, hard = { t, dg, len, deaths } } }
-- Nothing here is sent to anyone.
--
-- The run clock (3.10, Joe 05:07Z Dec 18, after Forever Dungeon Journal's):
--   * a run's len runs from its first fight inside (you entering combat, a
--     group kill or a boss pull) to its last boss kill; with no boss, to the
--     end of its last fight. Waiting, buffing and the walk in or out don't
--     count. run.t stays the moment you came in (the run's deed and its
--     feats, whose timers, like Strat 45's, start at the door).
--   * leaving and coming back within RESUME (a release after a wipe, a hearth
--     to repair) is the same run; the clock keeps running while you're out.
--     An end boss down (DungeonLore.IsEnd), or the reset message, ends it.
--   * Fastest (d.best) counts only runs that killed an end boss (clear).
--     Times saved before 3.10 were door to door and any boss counted: they
--     keep their length, marked old (d.bestOld, log runs without clk), and
--     the first clear on the new clock replaces the old best.
--   * gold = coin looted + the vendor price of every item you looted
--     (rolls you won too, kept or sold): log runs keep coin and items apart.
local ADDON, ns = ...
local Secret = ns.Secret

local DEEDS_KEEP, FOES_KEEP, LOOT_KEEP, SEEN_KEEP, RUNS_KEEP = 3000, 10, 300, 200, 10
local GEAR_HOLD = 30 * 60        -- played seconds a new piece must stay on
local PEEK = 10 * 60             -- a run under this with no boss is a peek
local RESUME = 30 * 60           -- out and back in within this: the same run
local CLOCK = 2                  -- the run clock log runs carry: 2 = first fight to last boss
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
    -- 3.10: every best saved so far was door to door, from any run with a
    -- boss. Marked old once, account-wide (no db.v bump: tables only change).
    if gdb and gdb.dgClock ~= CLOCK and type(gdb.dgChars) == "table" then
        for _, r in pairs(gdb.dgChars) do
            if type(r) == "table" then
                for _, d in pairs(type(r.dg) == "table" and r.dg or {}) do
                    if type(d) == "table" and d.best then d.bestOld = true end
                end
                local N = type(r.notes) == "table" and r.notes
                if N and N.fast then N.fast.old = true end
            end
        end
        gdb.dgClock = CLOCK
    end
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

-- The land a count goes to (test13 T2): outdoors, read at the moment of the
-- count, not only at the last zone change. A change missed (the map read
-- hidden, or not ready at login) sent Hillsbrad's creatures and coin to no
-- land, while the open campaign still counted them. In a run, the run's
-- entrance zone stays.
local Outdoor
local function Here(mapID)
    if mapID then return mapID end
    if not run and Outdoor then Outdoor() end
    return outside
end

local function Add(field, n, mapID)
    n = n or 1
    local z = Zone(Here(mapID))
    if z then z[field] = (z[field] or 0) + n end
    local p = Pve()
    if p and p[field] then p[field] = p[field] + n end
end

local function Deed(d)
    d.t = d.t or time()
    d.z = d.z or Here()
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

Outdoor = function()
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
            local guild = Get(GetGuildInfo, "party" .. i)
            list[#list + 1] = { name = name, class = (not Secret(class)) and class or nil,
                guild = type(guild) == "string" and guild ~= "" and guild or nil }
        end
    end
    return list
end

-- The run's length on its clock: first fight to last boss (or last fight).
-- A run that never fought has none.
local function Clocked(r)
    if not r.go then return 0 end
    local last = r.bosses[#r.bosses]
    local stop = last and last.t or r.fight or r.go
    return math.max(0, stop - r.go)
end

local function CloseRun()
    local r = run
    if not r then return end
    run, db.run = nil, nil
    -- out of the door: when you left; logged out inside: the last time seen there
    r.stop = r.out or (r.away and (r.seen or r.t)) or time()
    r.away, r.seen = nil, nil
    local inside = math.max(0, r.stop - r.t - (r.outSecs or 0))
    local len = Clocked(r)
    local bosses = #r.bosses
    r.kind = bosses == 0 and (not r.go or inside < PEEK) and "peek" or "run"
    local coin, items = r.gold or 0, r.goods or 0
    local gold = coin + items
    local R = Rec()
    if not R then return end
    local d = R.dg[r.id]
    if not d then
        d = { name = r.name, runs = 0, kills = 0, deaths = 0, bosses = {}, first = r.t }
        R.dg[r.id] = d
    end
    d.name, d.last = r.name, r.t
    d.kills, d.deaths, d.gold = d.kills + r.kills, d.deaths + r.deaths, (d.gold or 0) + gold
    if items > 0 then d.goods = (d.goods or 0) + items end
    d.wipes = (d.wipes or 0) + (r.wipes or 0)
    if r.rolls then
        d.rolls = d.rolls or { n = 0, won = 0, sum = 0 }
        d.rolls.n, d.rolls.sum, d.rolls.won = d.rolls.n + r.rolls.n, d.rolls.sum + r.rolls.sum, d.rolls.won + r.rolls.won
    end
    d.bwipes, d.bfast = d.bwipes or {}, d.bfast or {}
    for b, n in pairs(r.wiped or {}) do d.bwipes[b] = (d.bwipes[b] or 0) + n end
    for _, b in ipairs(r.bosses) do
        d.bosses[b.name] = (d.bosses[b.name] or 0) + 1
        if b.dur and b.dur > 0 and (not d.bfast[b.name] or b.dur < d.bfast[b.name]) then d.bfast[b.name] = b.dur end
    end
    if r.kind == "run" then
        d.runs, d.secs = d.runs + 1, (d.secs or 0) + inside
        if len > 0 then
            d.clk = d.clk or { n = 0, secs = 0 }
            d.clk.n, d.clk.secs = d.clk.n + 1, d.clk.secs + len
        end
        -- the run itself, for the dungeon's page
        local names = {}
        for _, b in ipairs(r.bosses) do names[#names + 1] = b.name end
        d.log = d.log or {}
        -- the dungeon's own feats (DungeonLore.lua): what this run earned
        local feats = ns.DungeonLore and ns.DungeonLore.Earned(r.id, { t = r.t, len = len, bosses = r.bosses,
            deaths = r.deaths, wipes = r.wipes or 0 }, d) or {}
        d.feats = d.feats or {}
        for _, k in ipairs(feats) do
            local e = d.feats[k] or { n = 0, first = r.t }
            e.n, e.last = e.n + 1, r.t
            d.feats[k] = e
        end
        d.log[#d.log + 1] = { t = r.t, len = len, clk = CLOCK, door = r.stop - r.t, clear = r.clear, wing = r.wing,
            bosses = names, kills = r.kills, deaths = r.deaths,
            wipes = r.wipes or 0, gold = gold > 0 and gold or nil, coin = coin > 0 and coin or nil,
            goods = items > 0 and items or nil, party = r.party or Mates(), drops = r.drops,
            feats = #feats > 0 and feats or nil }
        while #d.log > RUNS_KEEP do table.remove(d.log, 1) end
        if r.clear and len > 0 and (d.bestOld or not d.best or len < d.best) then d.best, d.bestAt, d.bestOld = len, r.t, nil end
        Add("runs", 1, r.z)
        -- companions: only a run that killed a boss counts
        if bosses > 0 then
            for _, m in ipairs(Mates()) do
                local e = R.mates[m.name] or { n = 0 }
                e.n, e.class, e.guild, e.last = e.n + 1, m.class or e.class, m.guild or e.guild, r.t
                R.mates[m.name] = e
            end
        end
        -- runs of note: fastest (with a boss), longest, hardest (most falls)
        local note = { t = r.t, dg = r.id, len = len, deaths = r.deaths }
        local N = R.notes
        if r.clear and len > 0 and (not N.fast or N.fast.old or len < N.fast.len) then N.fast = note end
        if not N.long or len > N.long.len then N.long = note end
        if r.deaths > 0 and (not N.hard or r.deaths > N.hard.deaths) then N.hard = note end
    end
    -- guildmates and allies hear of it once you're out (DgShare.lua)
    if r.kind == "run" and ns.DgShare then ns.DgShare.Announce(5) end
    if ns.Mugs and ns.Mugs.ScanSoon then ns.Mugs.ScanSoon() end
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

-- Out of the door and not back in time, or done: the run is over.
local function Over(r)
    return r.out and (r.done or time() - r.out > RESUME)
end

local function OpenRun(inst)
    if run and run.id == inst.id and not Over(run) then
        -- back in (a release after a wipe, a hearth to repair): the same run,
        -- and the time outside stays on its clock
        if run.out then run.outSecs, run.out = (run.outSecs or 0) + math.max(0, time() - run.out), nil end
        return
    end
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
        if run and not run.out then run.out = run.away and (run.seen or run.t) or time() end
        if run and Over(run) then CloseRun() end
        Outdoor()
    end
end

-- The clock's marks: the first fight starts it, the end of each fight is
-- kept for a run without a boss. Nothing counts from outside the door.
local function Fought(t)
    if run and not run.out then
        t = t or time()
        run.go = run.go or t
        run.fight = t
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
    -- 3.10.1: Forever has only C_Item's (the global was nil, so a fishing
    -- pole was never told apart and counted as a gear upgrade)
    local info = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    local cls, sub = select(7, pcall(info, id))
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
                R.kept[#R.kept + 1] = { t = p.t, item = p.link, q = p.q, slot = slot, dg = src.dg,
                    boss = src.boss, roll = src.roll, kind = src.kind, rivals = src.rivals }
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
    if ns.Mugs and ns.Mugs.ScanSoon then ns.Mugs.ScanSoon() end
    -- every drop of the run, for the dungeon's page: who won it, on what
    local w = type(drop.winner) == "table" and drop.winner or nil
    local function Boss()
        if not run then return nil end
        for _, b in ipairs(run.bosses) do if b.enc == encounterID then return b.name end end
        local last = run.bosses[#run.bosses]
        return last and last.name
    end
    local mine, top
    for _, r in ipairs(drop.rollInfos or {}) do
        if type(r) == "table" then
            if r.isSelf then mine = r end
            if r.isWinner then top = r end
        end
    end
    if run then
        local item = Str(drop.itemHyperlink)
        local q = item and tonumber(item:match("|cnIQ(%d)")) or nil
        if not q and item and C_Item then
            local id = tonumber(item:match("item:(%d+)"))
            q = id and Get(C_Item.GetItemQualityByID, id)
        end
        run.drops = run.drops or {}
        local e = { item = item, q = q, boss = Boss() }
        if w and not Secret(w.playerName) then
            e.winner, e.wclass, e.wroll, e.wkind = Str(w.playerName), Str(w.playerClass),
                type(w.roll) == "number" and w.roll or nil, NEED[w.state]
            e.me = w.isSelf and true or nil
        end
        if mine then e.roll, e.kind = type(mine.roll) == "number" and mine.roll or nil, NEED[mine.state] or "pass" end
        -- everyone's roll, for the item's tooltip (Joe 23:30Z): "name;class;roll;kind" strings, kept short
        local all = {}
        for _, r in ipairs(drop.rollInfos or {}) do
            if type(r) == "table" and not Secret(r.playerName) and r.playerName then
                local k = NEED[r.state] or (r.state == 5 and "pass") or nil
                if k then
                    all[#all + 1] = table.concat({ Str(r.playerName) or "?", Str(r.playerClass) or "",
                        type(r.roll) == "number" and tostring(r.roll) or "", k }, ";")
                end
            end
        end
        if #all > 0 then e.all = all end
        run.drops[#run.drops + 1] = e
        while #run.drops > 40 do table.remove(run.drops, 1) end
    end
    if not mine or type(mine.roll) ~= "number" then return end
    local kind = NEED[mine.state]
    local R = Rec()
    if not kind or not R then return end
    local item = Str(drop.itemHyperlink)
    local bucket = R.rolls[kind]
    bucket.n, bucket.sum = bucket.n + 1, bucket.sum + mine.roll
    local won = mine.isWinner and true or false
    local RL = R.rolls
    -- the fun ones: 1s rolled, the narrowest margins, who beats you most,
    -- the longest run of losses, the lowest roll that still won
    if mine.roll == 1 then RL.ones = (RL.ones or 0) + 1 end
    if mine.roll == 100 then RL.hundreds = (RL.hundreds or 0) + 1 end
    local second
    for _, r in ipairs(drop.rollInfos or {}) do
        if type(r) == "table" and not r.isWinner and type(r.roll) == "number" and NEED[r.state] == NEED[(top or mine).state]
            and (not second or r.roll > second) then second = r.roll end
    end
    if won and second and mine.roll - second <= 2 then RL.hairWon = (RL.hairWon or 0) + 1 end
    if not won and top and type(top.roll) == "number" and NEED[top.state] == kind and top.roll - mine.roll <= 2 then
        RL.hairLost = (RL.hairLost or 0) + 1
    end
    if won then
        RL.streak = 0
        RL.wstreak = (RL.wstreak or 0) + 1
        if RL.wstreak > (RL.hot or 0) then RL.hot = RL.wstreak end
        if second and (not RL.robbery or mine.roll < RL.robbery.roll) then
            RL.robbery = { roll = mine.roll, beat = second, item = Str(drop.itemHyperlink), t = time(), kind = kind }
        end
    else
        RL.streak, RL.wstreak = (RL.streak or 0) + 1, 0
        if RL.streak > (RL.dry or 0) then RL.dry = RL.streak end
        local who = top and not top.isSelf and Str(top.playerName)
        if who then
            RL.nemesis = RL.nemesis or {}
            local e = RL.nemesis[who] or { n = 0 }
            e.n, e.class, e.t = e.n + 1, Str(top.playerClass) or e.class, time()
            for _, m in ipairs(Mates()) do if m.name == who and m.guild then e.guild = m.guild end end
            -- the last few things they took from you
            e.items = e.items or {}
            local name = item and item:match("%[(.-)%]")
            if name then
                table.insert(e.items, 1, name)
                while #e.items > 3 do table.remove(e.items) end
            end
            RL.nemesis[who] = e
        end
    end
    -- and per dungeon
    if run then
        local b = run.rolls or { n = 0, won = 0, sum = 0 }
        b.n, b.sum, b.won = b.n + 1, b.sum + mine.roll, b.won + (won and 1 or 0)
        run.rolls = b
    end
    if won then
        bucket.won = bucket.won + 1
        local best = R.rolls.best
        if not best or mine.roll > best.roll then
            R.rolls.best = { roll = mine.roll, item = item, t = time(), kind = kind }
        end
        local id = item and tonumber(item:match("item:(%d+)"))
        if id and run then
            local rivals = {}
            for _, r in ipairs(drop.rollInfos or {}) do
                if type(r) == "table" and not r.isSelf and not Secret(r.playerName) then
                    rivals[#rivals + 1] = { name = Str(r.playerName), class = Str(r.playerClass),
                        roll = type(r.roll) == "number" and r.roll or nil, kind = NEED[r.state] or "pass" }
                end
            end
            local last = run.bosses[#run.bosses]
            R.loot[id] = { dg = run.id, t = time(), boss = last and last.name, roll = mine.roll, kind = kind, rivals = rivals }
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
    local z = Zone(Here())
    Add("mobs", 1)
    if z then
        z.xp = z.xp + (tonumber(xp) or 0)
        Foe(z, name)
    end
end

-- A chat line's format ("You receive loot: %sx%d.") as a whole-line pattern.
local function LinePattern(fmt)
    if type(fmt) ~= "string" then return nil end
    local p = fmt:gsub("%%%d?%$?s", "\1"):gsub("%%%d?%$?d", "\2")
    p = p:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    return "^" .. p:gsub("\1", "(.+)"):gsub("\2", "(%%d+)") .. "$"
end
local LOOT_ONE, LOOT_MANY, RESET

-- What an item you looted is worth: its vendor price (GetItemInfo's
-- sellPrice), the same for everyone. An item the client hasn't cached yet is
-- asked again a few times. It goes on the run you were in when it came.
local function Worth(link, n, r, tries)
    local ok, name, _, _, _, _, _, _, _, _, _, price = pcall(GetItemInfo, link)
    if not ok or not name then
        if (tries or 0) < 5 and C_Timer then
            C_Timer.After(1, function() if run == r then Worth(link, n, r, (tries or 0) + 1) end end)
        end
        return
    end
    price = (not Secret(price)) and tonumber(price) or 0
    if price > 0 then r.goods = (r.goods or 0) + price * n end
end

local function OnLoot(text)
    text = Str(text)
    if not (text and run) or run.out or type(GetItemInfo) ~= "function" then return end
    LOOT_ONE = LOOT_ONE or LinePattern(LOOT_ITEM_SELF)
    LOOT_MANY = LOOT_MANY or LinePattern(LOOT_ITEM_SELF_MULTIPLE)
    local link, n
    if LOOT_MANY then link, n = text:match(LOOT_MANY) end
    if not link and LOOT_ONE then link = text:match(LOOT_ONE) end
    link = link and link:match("|Hitem:[^|]+|h.-|h") and link
    if link then Worth(link, math.max(1, tonumber(n) or 1), run) end
end

local function OnMoney()
    local now = Get(GetMoney)
    if not now then return end
    local was = money
    money = now
    if not was or now <= was then return end
    if looting or GetTime() <= moneyUntil then
        Add("gold", now - was, run and run.z)
        if run then run.gold = (run.gold or 0) + now - was end
    end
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
    "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA", "ENCOUNTER_START", "ENCOUNTER_END", "PARTY_KILL", "PLAYER_DEAD",
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONEY", "PLAYER_MONEY", "LOOT_OPENED", "LOOT_CLOSED",
    "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED", "LOOT_HISTORY_UPDATE_DROP", "QUEST_TURNED_IN",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM",
}
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end

local HANDLERS = {
    PLAYER_ENTERING_WORLD = function(login, reload)
        -- a run left open by logging out inside ends where it was last seen,
        -- unless this is a /reload in the same dungeon
        if run and login and not reload then
            run.away = true
            -- logged out inside long ago: that run ended where it was last seen
            if not run.out and time() - (run.seen or run.t) > RESUME then run.out = run.seen or run.t CloseRun() end
        end
        Where()
        if run then run.away = nil end
        money = Get(GetMoney)
        Snapshot()
    end,
    ZONE_CHANGED_NEW_AREA = Where,
    ENCOUNTER_START = function(id, name)
        if not run then return end
        Fought()
        name = Str(name)
        if name then
            run.pull = run.pull or {}
            run.pull[name] = time()
            run.pulls = run.pulls or {}
            local pr = run.pulls[name] or { n = 0 }
            pr.n = (pr.n or 0) + 1
            run.pulls[name] = pr
            run.activePull = { id = (not Secret(id)) and id or nil, name = name, start = time(), n = pr.n }
            if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
        end
    end,
    ENCOUNTER_END = function(id, name, _, _, success)
        if not run or Secret(success) then return end
        name = Str(name)
        if not name then return end
        local pulled = run.pull and run.pull[name]
        if run.pull then run.pull[name] = nil end
        run.activePull = nil
        -- a fight that ends without a kill: a wipe on that boss
        if success ~= 1 then
            run.wipes = (run.wipes or 0) + 1
            run.wiped = run.wiped or {}
            run.wiped[name] = (run.wiped[name] or 0) + 1
            if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
            return
        end
        local dur = pulled and math.max(0, time() - pulled) or nil
        local list = run.bosses
        list[#list + 1] = { name = name, t = time(), enc = (not Secret(id)) and id or nil, dur = dur }
        local isBest = false
        if dur and dur > 0 then
            run.pulls = run.pulls or {}
            local pr = run.pulls[name] or { n = 1 }
            pr.cleared = true
            if not pr.best or dur < pr.best then pr.best = dur isBest = true end
            run.pulls[name] = pr
        end
        if not run.out then run.go = run.go or pulled or time() end
        -- an end boss: the run is a clear, and over once you leave (a wing's
        -- end that leads on to another part stays open: DungeonLore.IsEnd)
        local DL = ns.DungeonLore
        local isEnd, goesOn = true, false
        if DL then isEnd, goesOn = DL.IsEnd(run.id, run.name, name) end
        if isEnd then
            run.clear, run.wing = true, name
            if not goesOn then run.done = true end
        end
        local party = Mates()
        if #party > 0 then run.party = party end
        Deed({ k = "boss", z = run.z, dg = run.id, name = name, enc = (not Secret(id)) and id or nil })
        if ns.HudInstance then
            if ns.HudInstance.OnBossKill then pcall(ns.HudInstance.OnBossKill, name, dur, isBest) end
            if ns.HudInstance.Refresh then pcall(ns.HudInstance.Refresh) end
        end
        if ns.Mugs and ns.Mugs.ScanSoon then ns.Mugs.ScanSoon() end
    end,
    PARTY_KILL = function()
        if run then run.kills = run.kills + 1 Fought() end
    end,
    PLAYER_REGEN_DISABLED = function() Fought() end,
    PLAYER_REGEN_ENABLED = function() if run and run.go then Fought() end end,
    CHAT_MSG_LOOT = function(text) OnLoot(text) end,
    CHAT_MSG_SYSTEM = function(text)
        -- "Scholomance has been reset.": a run you're out of is over
        text = Str(text)
        RESET = RESET or LinePattern(INSTANCE_RESET_SUCCESS)
        if run and run.out and text and RESET and text:match(RESET) then CloseRun() end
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
    if run and not run.out then run.seen = time() end
    if run and Over(run) then CloseRun() end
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

-- Read-only snapshot of the active dungeon or raid run (for HudInstance.lua).
function Deeds.Live()
    if not run then return nil end
    local R = Rec()
    local d = R and R.dg and R.dg[run.id] or nil
    local DL = ns.DungeonLore
    local lore = DL and DL.BY and DL.BY[run.id] or nil
    return {
        id = run.id,
        name = run.name,
        diff = run.diff,
        t = run.t,
        go = run.go,
        fight = run.fight,
        elapsed = run.go and math.max(0, time() - run.go) or 0,
        best = (d and not d.bestOld) and d.best or nil,
        bestOld = d and d.bestOld or nil,
        bfast = d and d.bfast or {},
        bosses = run.bosses or {},
        bossList = lore and lore.bosses or nil,
        wipes = run.wipes or 0,
        deaths = run.deaths or 0,
        kills = run.kills or 0,
        gold = (run.gold or 0) + (run.goods or 0),
        rolls = run.rolls,
        activePull = run.activePull,
        pulls = run.pulls or {},
    }
end

-- for tests
Deeds._CloseRun, Deeds._CheckGear = CloseRun, CheckGear
