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
--     hist = { "t,length,clock,bosses,deaths,gold,mobs" ... } one short line for
--            every run (Deeds.Hist reads it), so the Run history keeps the
--            ones the log has let go; begins with the runs still in the log
--     looted (a log run's, 3.12.0) = { { item, q, boss, t, count } ... } what
--            you took off its bosses' corpses that wasn't rolled for, in the
--            order you took it. Never in drops and in no count. {} is a run
--            with nothing taken; without the key it wasn't being recorded.
--     farm = what farming it made (Farm.lua); a farm's log run has farm = when
--            that farm began, and none of best, fast, full, clk, bfast and
--            notes below has anything of it
--     bdeaths = { [boss] = n } your deaths while that boss was being fought,
--            also on a log run, a night, and a raid boss (deaths)
--   rolls = { need = { n, sum, won }, greed = { n, sum, won },
--             best = { roll, item, t, kind }, cruel = { roll, beat, item, t, kind },
--             months = { ["2026-12" or "earlier"] = { need = { n, won }, greed = { n, won } } },
--             counted = { need = { n, won }, greed = { n, won } } the totals months has },
--             (3.12.0, Deeds.RollMonths; a friend's record too, from their totals)
--   mates = { [name] = { n, class, guild, last } }   party members when a run with a boss ends
--   loot  = { [itemID] = { dg, t, boss, roll, kind, rivals = { { name, class, roll, kind } } } }
--                                                items you won in a run, and the roll that won them
--   kept  = { { t, item, q, slot, dg, boss, roll, kind, rivals } ... }
--                                                gear won in a dungeon you kept on, newest last
--   notes = { fast, long, hard = { t, dg, len, deaths } },
--   open  = the run still going (db.run itself), so other characters and the
--           journal count it before it closes (Deeds.View)
--   raids = { [instanceID] = { name, nights, secs, kills, deaths, wipes, gold, goods, first, last,
--             bosses = { [encounter ID, or the name while no ID is known] = { name, n, wipes, first, last, best } },
--             log = { { t, stop, secs, go, fight | len, kills, deaths, wipes, gold, coin, goods,
--                       bosses = { { name, enc, t, dur } }, pulls, party, drops,
--                       roster = "Name;CLASS,Name;CLASS" } } } } }
--           a raid's record: one row a night (visits up to NIGHT apart), the
--           last NIGHTS_KEEP nights, everyone's rolls for the last ROLLS_KEEP.
--           dg keeps a raid's visits too (marked raid), for older versions and
--           for what Life.lua and Mugs.lua read; the journal shows the nights.
-- pulls (a log run's or a night's): every boss pull, "t,seconds,1 (killed), 0
--   (a wipe) or 2 (the boss reset, the group lived),encounter ID,name" joined
--   by ";" (Deeds.Pulls reads it).
-- Only totals, bosses and dates are sent to anyone (DgShare.lua).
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
--   * a farm's run (3.12.0) is timed from the door to when you last left it.
--     So does going back in with another group (OtherGroup).
--   * Fastest counts only full clears (3.10.5, DungeonLore.Full: every boss
--     but the optional ones, by wing where a dungeon is run by wing, or the
--     Emperor's run in Blackrock Depths): d.fast = { [key] = { len, t, old,
--     journal } }, and d.best / bestAt / bestOld the shortest of them.
--     Times saved before 3.10 were door to door: marked old, and the first
--     full clear on the new clock replaces them. The best of before 3.10.5
--     (any end boss) is kept in d.bestWas; d.cleared: an end boss has died.
--   * the average beside it covers the same runs (3.10.6): d.full = { [key] =
--     { n, secs } }, every full clear on this clock. d.clk is every timed run.
--     R.timesFrom: the Dungeon Journal's times worked out again (JournalTimes).
--   * runs read once from the Forever Dungeon Journal (OldJournal.lua) are
--     marked journal: their clock starts at the first kill, and they have no
--     wipes or loot. R.journal = { t, runs, first, last } once that's done.
--   * gold = coin looted + the vendor price of every item you looted
--     (rolls you won too, kept or sold): log runs keep coin and items apart.
--     Worn gear going into the bags isn't loot, nor what a disenchant makes
--     (3.12.0): the item it came from was counted when you looted it.
local ADDON, ns = ...
local Secret = ns.Secret

local DEEDS_KEEP, FOES_KEEP, LOOT_KEEP, SEEN_KEEP, RUNS_KEEP = 3000, 10, 300, 200, 10
local GEAR_HOLD = 30 * 60        -- played seconds a new piece must stay on
local PEEK = 10 * 60             -- a run under this with no boss is a peek
local RESUME = 30 * 60           -- out and back in within this: the same run
local NIGHT = 4 * 3600           -- a raid's visits this close together are one night
local NIGHTS_KEEP, ROLLS_KEEP, PULLS_KEEP = 50, 10, 200
local HIST_KEEP = 1000           -- one-line runs a dungeon (about 40 bytes each)
local CLOCK = 2                  -- the run clock log runs carry: 2 = first fight to last boss
local SKIP_SLOT = { [0] = true, [4] = true, [19] = true, [20] = true, [21] = true, [22] = true, [23] = true }

local db, gdb
local Deeds = {}
ns.Deeds = Deeds

local run                        -- the open run (db.run, kept across /reload)
local world = { coin = 0, goods = 0, market = 0, rolls = { n = 0, won = 0, sum = 0 }, drops = {} }
local outside                    -- the last zone outside an instance
local money, moneyUntil = nil, 0 -- loot money: PLAYER_MONEY right after a loot line
local looting = false
local bagSnap, bagReady = nil, false
local nonLootUI = {}             -- merchant/bank/mail/trade open -> suppress bag-delta loot
local clock0                     -- GetTime() when the played clock last ticked
local questCoinUntil = 0         -- suppress PLAYER_MONEY briefly after a quest turn-in reward
local pendingMoney, pendingMoneyAt = 0, 0 -- PLAYER_MONEY firing just before CHAT_MSG_MONEY
local seen = {}                  -- loot drops already counted (this session)

local function GetItemInfoFn()
    return (C_Item and C_Item.GetItemInfo) or GetItemInfo
end

local function ContainerSlots(bag)
    if C_Container and C_Container.GetContainerNumSlots then
        local ok, n = pcall(C_Container.GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    elseif GetContainerNumSlots then
        local ok, n = pcall(GetContainerNumSlots, bag)
        if ok and type(n) == "number" then return n end
    end
end

local function ContainerItem(bag, slot)
    if C_Container and C_Container.GetContainerItemInfo then
        local ok, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        if ok and type(info) == "table" then
            return info.itemID, info.stackCount or 1, info.hyperlink
        end
    elseif GetContainerItemInfo then
        local ok, _, count, _, _, _, _, link, _, _, id = pcall(GetContainerItemInfo, bag, slot)
        if ok and (id or link) then
            id = id or (type(link) == "string" and tonumber(link:match("item:(%d+)")))
            return id, count or 1, link
        end
    end
end

local function HasContainerAPI()
    return (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo)
        or (GetContainerNumSlots and GetContainerItemInfo)
end

local function ScanBags()
    if not HasContainerAPI() then return nil end
    local counts, links = {}, {}
    for bag = 0, 4 do
        local n = ContainerSlots(bag) or 0
        for slot = 1, n do
            local id, cnt, link = ContainerItem(bag, slot)
            if type(id) == "number" and type(cnt) == "number" and cnt > 0 then
                counts[id] = (counts[id] or 0) + cnt
                if type(link) == "string" and not Secret(link) then links[id] = link end
            end
        end
    end
    return counts, links
end

local ScanWorn
local function ResetBagSnap()
    ScanWorn()
    if HasContainerAPI() then
        bagSnap = ScanBags()
        bagReady = bagSnap ~= nil
    else
        bagSnap, bagReady = nil, false
    end
end

local function NonLootOpen()
    for _, v in pairs(nonLootUI) do if v then return true end end
    return false
end

-- This client doesn't always say that one of them closed (its own mail window goes
-- by PLAYER_INTERACTION_MANAGER_FRAME_HIDE, not MAIL_CLOSED), and then nothing you
-- looted counted until a /reload. So that event closes it too, a loading screen
-- closes them all, and so does looting a corpse with the window nowhere to be seen.
local WINDOWS = { merchant = "MerchantFrame", mail = "MailFrame", bank = "BankFrame", trade = "TradeFrame" }
local INTERACTION = { [5] = "merchant", [8] = "bank", [17] = "mail", [67] = "bank", [68] = "bank" }   -- Enum.PlayerInteractionType
local function Unstick(all)
    for k, name in pairs(WINDOWS) do
        local f = _G[name]
        if nonLootUI[k] and (all or not (f and f.IsShown and f:IsShown())) then
            nonLootUI[k] = nil
        end
    end
end

local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end

local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
end
local function Str(v) return type(v) == "string" and not Secret(v) and v or nil end

---------------------------------------------------------------- storage

local function ResetWorld()
    local campStart = db and db.campaign and db.campaign.start or nil
    world = { campStart = campStart, coin = 0, goods = 0, market = 0, rolls = { n = 0, won = 0, sum = 0 }, drops = {} }
    if db then db.worldSession = world end
    return world
end

local function EnsureWorld()
    if not db then return world end
    local campStart = db.campaign and db.campaign.start or nil
    if type(db.worldSession) ~= "table" then
        return ResetWorld()
    end
    world = db.worldSession
    -- Reset open-world session counters only when a brand-new campaign starts
    if campStart and world.campStart and world.campStart ~= campStart then
        return ResetWorld()
    end
    if campStart and not world.campStart then world.campStart = campStart end
    world.coin = world.coin or 0
    world.goods = world.goods or 0
    world.market = world.market or 0
    world.rolls = type(world.rolls) == "table" and world.rolls or { n = 0, won = 0, sum = 0 }
    world.drops = type(world.drops) == "table" and world.drops or {}
    return world
end

local function Bind()
    db, gdb = ns.db, ns.gdb
    if not db then return end
    db.deeds = db.deeds or {}
    db.zstat = db.zstat or {}
    db.deedClock = db.deedClock or 0
    for _, r in pairs(gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}) do
        if type(r) == "table" then Deeds.RollMonths(r.rolls) end
    end
    db.rollSeen = db.rollSeen or {}
    for _, k in ipairs(db.rollSeen) do seen[k] = true end
    run = db.run
    EnsureWorld()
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

local function Best(d)
    d.best, d.bestAt, d.bestOld = nil, nil, nil
    for _, f in pairs(d.fast or {}) do
        if not d.best or (d.bestOld and not f.old) or (not d.bestOld) == (not f.old) and f.len < d.best then
            d.best, d.bestAt, d.bestOld = f.len, f.t, f.old
        end
    end
end
-- A time for Fastest, if it's a full clear and the best of its kind.
local function Fast(d, id, len, t, bosses, old, journal)
    local key = len and len > 0 and ns.DungeonLore and ns.DungeonLore.Full(id, d.name, bosses)
    if not key then return end
    d.fast = d.fast or {}
    local e = d.fast[key]
    if e and (old and not e.old or (not old) == (not e.old) and e.len <= len) then return end
    d.fast[key] = { len = len, t = t, old = old or nil, journal = journal or nil }
    Best(d)
end

-- Every full clear on the run clock, by kind: { [key] = { n, secs } }, for the
-- average beside Fastest. A record from before 3.10.6 begins with the ones it
-- still knows: the runs in its log, and each fastest the log has let go.
local function Fulls(id, d)
    if d.full then return d.full end
    local out, had, DL = {}, {}, ns.DungeonLore
    local function Count(key, len)
        local e = out[key] or { n = 0, secs = 0 }
        e.n, e.secs = e.n + 1, e.secs + len
        out[key] = e
    end
    for _, e in ipairs(d.log or {}) do
        local key = e.clk and not e.farm and (e.len or 0) > 0 and DL and DL.Full(id, d.name, e.bosses)
        if key then Count(key, e.len) had[e.t or 0] = true end
    end
    for key, f in pairs(d.fast or {}) do
        if not f.old and not had[f.t or 0] then Count(key, f.len) end
    end
    return out
end
Deeds.Fulls = Fulls
-- One more of them. Before the run goes into the log or Fast, or a record
-- from before would count it twice.
local function AddFull(d, id, len, bosses)
    d.full = Fulls(id, d)
    local key = len and len > 0 and ns.DungeonLore and ns.DungeonLore.Full(id, d.name, bosses)
    if not key then return end
    local e = d.full[key] or { n = 0, secs = 0 }
    e.n, e.secs = e.n + 1, e.secs + len
    d.full[key] = e
end

-- 3.10.5, once, account-wide: Fastest becomes the full-clear record, worked
-- out again from the runs still in the log. The best so far is kept aside.
ns.OnBind(function()
    if not (gdb and not gdb.dgFull and type(gdb.dgChars) == "table") then return end
    for _, r in pairs(gdb.dgChars) do
        for id, d in pairs(type(r) == "table" and type(r.dg) == "table" and r.dg or {}) do
            if type(d) == "table" and d.best and not d.bestWas then
                d.cleared = true
                d.bestWas = { len = d.best, t = d.bestAt, old = d.bestOld }
                d.best, d.bestAt, d.bestOld = nil, nil, nil
                pcall(function()
                    for _, e in ipairs(d.log or {}) do Fast(d, id, e.len, e.t, e.bosses, not e.clk) end
                    -- one run and no log (an early test build): the totals are that run
                    if #(d.log or {}) == 0 and d.runs == 1 then
                        local names = {}
                        for b, n in pairs(d.bosses or {}) do if n > 0 then names[#names + 1] = b end end
                        Fast(d, id, d.bestWas.len, d.bestWas.t, names, d.bestWas.old)
                    end
                end)
            end
        end
    end
    gdb.dgFull = 1
end)
ns.OnBind(function()
    for _, r in pairs(gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}) do
        for id, d in pairs(type(r) == "table" and type(r.dg) == "table" and r.dg or {}) do
            if type(d) == "table" and not d.full and not d.raid then
                -- (what counts as full can have changed since: OPTIONAL)
                pcall(function() for _, e in ipairs(d.log or {}) do if e.clk and not e.farm then Fast(d, id, e.len, e.t, e.bosses, nil, e.journal) end end end)
                local ok, full = pcall(Fulls, id, d)
                if ok then d.full = full end
            end
        end
    end
end)

-- This character's dungeon record, account-wide.
-- Need and Greed by month, for the Record: what the totals gained since the
-- last look goes to one month (id, or this one). Works for a friend's record
-- too, which has only totals. The first look has rolls with no date: they
-- began on 16 December 2026, so until the year is out they're all that
-- month's, and later they go under "earlier".
function Deeds.RollMonths(rl, id)
    if type(rl) ~= "table" then return end
    local first = type(rl.months) ~= "table"
    if first then rl.months, rl.counted = {}, nil end
    local seen = type(rl.counted) == "table" and rl.counted or {}
    rl.counted = seen
    local this = date("%Y-%m")
    id = first and (this == "2026-12" and this or "earlier") or id or this
    for _, k in ipairs({ "need", "greed" }) do
        local b, was = type(rl[k]) == "table" and rl[k] or {}, seen[k] or { n = 0, won = 0 }
        local n, won = b.n or 0, b.won or 0
        -- lower than before: their record began again, so all of it is new
        if n < was.n or won < was.won then was = { n = 0, won = 0 } end
        if n > was.n or won > was.won then
            local m = rl.months[id] or {}
            rl.months[id] = m
            for _, kind in ipairs({ "need", "greed" }) do m[kind] = m[kind] or { n = 0, won = 0 } end
            m[k].n, m[k].won = m[k].n + n - was.n, m[k].won + won - was.won
        end
        seen[k] = { n = n, won = won }
    end
end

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

-- A favorite campaign keeps its deeds: the list is cut from its oldest deed
-- that no favorite owns.
local function Favored(t) return ns.Campaign and ns.Campaign.FavoriteAt(t) end
local function TrimDeeds(list)
    local i = 1
    while #list > DEEDS_KEEP and i <= #list do
        if Favored(list[i].t) then i = i + 1 else table.remove(list, i) end
    end
end
-- How far back the list is whole: before this, only favorites' deeds are left.
local function DeedsSince()
    if #db.deeds < DEEDS_KEEP then return nil end
    for _, d in ipairs(db.deeds) do if not Favored(d.t) then return d.t end end
end

-- A run leaving its dungeon's log goes with the favorite campaign it was in,
-- if there is one (c.runlog), so that campaign's replay keeps its details.
local function LetGo(id, e)
    local c = Favored(e.t)
    if not c then return end
    c.runlog = c.runlog or {}
    c.runlog[#c.runlog + 1] = { dg = id, run = e }
end
-- A dungeon's runs with their details, oldest first: its log and the ones
-- favorites still hold. For the replay; the dungeon's page shows the log.
function Deeds.RunLog(id)
    local R = Rec()
    local d = R and R.dg and R.dg[id]
    local out = {}
    for _, c in ipairs(ns.Campaign and ns.Campaign.Favorites() or {}) do
        for _, e in ipairs(c.runlog or {}) do if e.dg == id then out[#out + 1] = e.run end end
    end
    if #out == 0 then return d and d.log or out end
    for _, e in ipairs(d and d.log or {}) do out[#out + 1] = e end
    table.sort(out, function(a, b) return (a.t or 0) < (b.t or 0) end)
    return out
end

local function Deed(d)
    d.t = d.t or time()
    d.z = d.z or Here()
    local list = db.deeds
    list[#list + 1] = d
    TrimDeeds(list)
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
    if not ok then return nil end
    if Secret(kind) or Secret(id) then return nil, true end   -- hidden: no telling where you are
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
            local full = ns.FullName and ns.FullName("party" .. i)
            full = (type(full) == "string" and full ~= "" and not Secret(full) and ns.DisplayName and ns.DisplayName(full)) or nil
            list[#list + 1] = { name = name, full = full, class = (not Secret(class)) and class or nil,
                guild = type(guild) == "string" and guild ~= "" and guild or nil }
        end
    end
    return list
end

-- The run's length on its clock: first fight to last boss (or last fight).
-- A run that never fought has none. A farm's run goes from the door to the
-- door: in to when you last left (Joe, 2026-12-30: "the current instance
-- counter in farm mode needs to reset when you re-enter").
local function Clocked(r)
    if not r.go then return 0 end
    if r.farm then return math.max(0, (r.stop or r.out or time()) - r.t) end
    local last = r.bosses[#r.bosses]
    local stop = last and last.t or r.fight or r.go
    return math.max(0, stop - r.go)
end
Deeds.Clocked = Clocked

local function PackPulls(list)
    local out = {}
    for _, p in ipairs(list or {}) do
        out[#out + 1] = ("%d,%s,%d,%s,%s"):format(p.t - (p.dur or 0), p.dur or "", p.kill and 1 or p.reset and 2 or 0, p.enc or "",
            ((p.name or ""):gsub(";", "")))
    end
    return #out > 0 and table.concat(out, ";") or nil
end
-- { t (when it was pulled), dur, kill, reset, enc, name } a pull, oldest first.
function Deeds.Pulls(s)
    local out = {}
    for x in (type(s) == "string" and s or ""):gmatch("[^;]+") do
        local t, dur, kill, enc, name = x:match("^(%d+),(%d*),([012]),(%d*),(.*)$")
        if t then out[#out + 1] = { t = tonumber(t), dur = tonumber(dur), kill = kill == "1", reset = kill == "2" or nil, enc = tonumber(enc), name = name } end
    end
    return out
end

-- A run in one line for d.hist; "~" on the clock: its length is an estimate;
-- "2f" and a time: a run of the farm that began then (3.12.0; an older version
-- reads it as a run with no clock, and an eighth figure would lose it the run).
local function HistLine(e)
    return ("%d,%d,%s,%d,%s,%s,%s"):format(e.t or 0, e.len or 0, e.farm and (e.clk or "") .. "f" .. e.farm or e.estimated and "~" or e.clk or "", #(e.bosses or {}),
        e.deaths or "", e.gold and math.floor(e.gold) or "", e.kills or "")
end
-- { t, len, clk, estimated, n (bosses), deaths, gold, kills } a run, as it was written.
function Deeds.Hist(d)
    local out = {}
    for _, s in ipairs(type(d) == "table" and type(d.hist) == "table" and d.hist or {}) do
        -- (its mobs came a build later: a line may end at its gold)
        local t, len, clk, n, deaths, gold, kills = tostring(s):match("^(%d+),(%d+),([^,]*),(%d+),(%d*),(%d*),?(%d*)$")
        if t then
            local on, farm = clk:match("^(%d*)f(%d+)$")
            clk = on or clk
            out[#out + 1] = { t = tonumber(t), len = tonumber(len), clk = tonumber(clk), farm = tonumber(farm or ""), estimated = clk == "~" or nil,
                n = tonumber(n), deaths = tonumber(deaths), gold = tonumber(gold), kills = tonumber(kills) }
        end
    end
    return out
end
local function AddTo(into, from)
    if not (from and next(from)) then return into end
    into = into or {}
    for k, n in pairs(from) do into[k] = (into[k] or 0) + n end
    return into
end

-- Everyone in the raid (or party), by full name: { [name] = class or "" }.
local function Roster(into)
    local raid = IsInRaid and Get(IsInRaid)
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        local name = Get(UnitName, u)
        if type(name) == "string" and name ~= "" and name ~= UNKNOWNOBJECT then
            local full = ns.FullName and ns.FullName(u)
            full = type(full) == "string" and not Secret(full) and full ~= "" and ns.DisplayName and ns.DisplayName(full) or name
            local _, _, class = pcall(UnitClass, u)
            into[full] = Str(class) or into[full] or ""
        end
    end
    return into
end

-- The group's units that are in this fight: the dead, and the living in sight
-- now or when it began (was). Not the offline, nor the ones still in town.
local function InFight(was)
    local raid = IsInRaid and Get(IsInRaid)
    local list = raid and {} or { "player" }
    for i = 1, raid and 40 or 4 do
        local u = (raid and "raid" or "party") .. i
        if Get(UnitExists, u) and Get(UnitIsConnected, u) ~= false and (Get(UnitIsVisible, u) ~= false
            or Get(UnitIsDeadOrGhost, u) == true or was and was[Str(Get(UnitName, u)) or u]) then list[#list + 1] = u end
    end
    return list
end
-- Did the group wipe? The game reports a boss that went back to its place just
-- as it reports a wipe (4 of Joe's 8 failed Hyjal fights on 2026-12-19: at most
-- a third were dead; in the four wipes over 80%). So: you and four in five are
-- dead, or everyone but you.
local function Wiped(units)
    local dead, me = 0, Get(UnitIsDeadOrGhost, "player") == true
    for _, u in ipairs(units) do if Get(UnitIsDeadOrGhost, u) == true then dead = dead + 1 end end
    if me then return dead >= 0.8 * #units end
    return #units > 1 and dead == #units - 1
end
-- A wipe anywhere, not only where the game reports a boss: the group is down
-- (Wiped, over who was there when the fight began). Counted once, until you're
-- up again; it's the boss's if one was being fought, or had just been.
local LATE = 30                  -- seconds after a boss went back that the last ones may fall
local fightWith                  -- who was in sight in the last fight
local watching                   -- looking while you're dead
local function SawFight()
    fightWith = {}
    for _, u in ipairs(InFight()) do fightWith[Str(Get(UnitName, u)) or u] = true end
end
local function CountWipe(name)
    run.down = name or true
    run.wipes = (run.wipes or 0) + 1
    if name then
        run.wiped = run.wiped or {}
        run.wiped[name] = (run.wiped[name] or 0) + 1
    end
end
local function CheckWipe()
    if not run or (run.out and not run.deadOut) then return end
    local me = Get(UnitIsDeadOrGhost, "player") == true
    local pull = run.activePull
    local was = pull and pull.there or fightWith
    if not was then return end
    local units = InFight(was)
    if #units < (me and 2 or 3) or not Wiped(units) then
        if not me then run.down = nil end
        return
    end
    if run.down then return end
    local last = not pull and run.pullLog and run.pullLog[#run.pullLog]
    if last and last.reset and time() - last.t <= LATE then last.reset = nil else last = nil end
    CountWipe(pull and pull.name or last and last.name or nil)
    return true
end
local function PackRoster(set)
    local out = {}
    for name, class in pairs(set) do out[#out + 1] = name .. ";" .. class end
    table.sort(out)
    return #out > 0 and table.concat(out, ",") or nil
end
function Deeds.Roster(s)
    local out = {}
    for name, class in (type(s) == "string" and s or ""):gmatch("([^;,]+);([^,]*)") do out[name] = class end
    return out
end

local function IsRaid(id, kind)
    return kind == "raid" or (ns.DungeonLore and ns.DungeonLore.RAIDS and ns.DungeonLore.RAIDS[id]) or false
end
Deeds.IsRaid = IsRaid

-- A raid boss's entry: by encounter ID once one is known (names get
-- shortened or change; IDs don't).
local function RaidBoss(X, enc, name)
    local e = enc and X.bosses[enc]
    if not e then
        local key
        for k, b in pairs(X.bosses) do if b.name == name and (type(k) == "string" or not enc) then key = k break end end
        e = key and X.bosses[key] or { n = 0, wipes = 0 }
        if enc and key then X.bosses[key] = nil end
        X.bosses[enc or key or name] = e
    end
    e.name = name
    return e
end

-- One visit to a raid, into its night: the night it falls beside (either
-- side: a held visit can come late), unless a boss it killed already died
-- that night (another copy). v = { t, stop, secs, go, fight | len, kills, deaths,
-- wipes, coin, goods, bosses, pullLog | pulls, roster, party, drops }.
local function WriteNight(R, id, name, v)
    R.raids = R.raids or {}
    local X = R.raids[id] or { nights = 0, secs = 0, kills = 0, deaths = 0, wipes = 0, gold = 0, bosses = {}, log = {} }
    local night
    for _, n in ipairs(X.log) do
        if v.t - n.stop <= NIGHT and n.t - v.stop <= NIGHT then
            local again = false
            for _, a in ipairs(n.bosses) do
                for _, b in ipairs(v.bosses) do if a.name == b.name then again = true end end
            end
            if not again then night = n end
        end
    end
    local fought = #v.bosses > 0 or v.pulls or v.run
    if not night then
        if not fought then return end
        night = { t = v.t, stop = v.stop, secs = 0, kills = 0, deaths = 0, wipes = 0, bosses = {} }
        X.log[#X.log + 1] = night
        X.nights = X.nights + 1
    end
    R.raids[id] = X
    X.name = name
    X.first, X.last = math.min(X.first or v.t, v.t), math.max(X.last or 0, v.t)
    night.t, night.stop = math.min(night.t, v.t), math.max(night.stop, v.stop)
    if v.go then
        night.go, night.fight = math.min(night.go or v.go, v.go), math.max(night.fight or 0, v.fight or v.go)
    elseif v.len then night.len = (night.len or 0) + v.len end
    for _, k in ipairs({ "secs", "kills", "deaths", "wipes" }) do
        night[k] = night[k] + (v[k] or 0)
        X[k] = X[k] + (v[k] or 0)
    end
    for _, k in ipairs({ "coin", "goods" }) do
        if (v[k] or 0) > 0 then night[k] = (night[k] or 0) + v[k] end
    end
    local gold = (v.coin or 0) + (v.goods or 0)
    X.gold = X.gold + gold
    if (v.goods or 0) > 0 then X.goods = (X.goods or 0) + v.goods end
    if gold > 0 then night.gold = (night.gold or 0) + gold end
    for _, b in ipairs(v.bosses) do
        night.bosses[#night.bosses + 1] = { name = b.name, enc = b.enc, t = b.t, dur = b.dur }
        local e = RaidBoss(X, b.enc, b.name)
        e.n = e.n + 1
        if b.t then e.first, e.last = math.min(e.first or b.t, b.t), math.max(e.last or 0, b.t) end
        if b.dur and b.dur > 0 and (not e.best or b.dur < e.best) then e.best = b.dur end
    end
    table.sort(night.bosses, function(a, b) return (a.t or 0) < (b.t or 0) end)
    for b, n in pairs(v.bdeaths or {}) do
        local enc
        for _, p in ipairs(Deeds.Pulls(v.pulls)) do if p.name == b then enc = p.enc or enc end end
        local e = RaidBoss(X, enc, b)
        e.deaths = (e.deaths or 0) + n
    end
    night.bdeaths = AddTo(night.bdeaths, v.bdeaths)
    for _, p in ipairs(Deeds.Pulls(v.pulls)) do
        if not p.kill and not p.reset then local e = RaidBoss(X, p.enc, p.name) e.wipes = e.wipes + 1 end
    end
    if v.pulls then
        local early = night.pulls and Deeds.Pulls(v.pulls)[1].t < Deeds.Pulls(night.pulls)[1].t
        night.pulls = not night.pulls and v.pulls or early and (v.pulls .. ";" .. night.pulls) or (night.pulls .. ";" .. v.pulls)
    end
    if v.party and #v.party > 0 then night.party = v.party end
    if v.roster then
        local set = Deeds.Roster(night.roster)
        for n, c in pairs(v.roster) do set[n] = c ~= "" and c or set[n] or "" end
        night.roster = PackRoster(set)
    end
    if v.drops and #v.drops > 0 then
        local all = {}
        for _, d in ipairs(night.drops or {}) do all[#all + 1] = d end
        for _, d in ipairs(v.drops) do all[#all + 1] = d end
        night.drops = all
    end
    if v.calls and #v.calls > 0 then
        local all = {}
        for _, c in ipairs(night.calls or {}) do all[#all + 1] = c end
        for _, c in ipairs(v.calls) do all[#all + 1] = c end
        night.calls = all
    end
    table.sort(X.log, function(a, b) return a.t < b.t end)
    while #X.log > NIGHTS_KEEP do table.remove(X.log, 1) end
    local old = X.log[#X.log - ROLLS_KEEP]
    if old and old.drops then
        old.drops = Copy(old.drops)
        for _, d in ipairs(old.drops) do d.all = nil end
    end
    if old and old.calls then      -- the leading roll, the winner's and yours stay
        old.calls = Copy(old.calls)
        for _, c in ipairs(old.calls) do
            local keep = {}
            for i, s in ipairs(c.all or {}) do
                local name = s:match("^[^;]*")
                if i == 1 or name == c.winner or ns.IsMe(name) then keep[#keep + 1] = s end
            end
            c.all = keep
        end
    end
end

-- What each half of an instance with two (DungeonLore.HALVES) has of its
-- totals: d.parts[1 or 2] = { runs, secs, kills, ... , feats = { [key] = n } },
-- and d.upper[t] = true for a run in the second. New keys (after 3.10.5),
-- begun from the runs still in the log; runs let go before that aren't in
-- them, so the parts may come to less than the totals (Deeds.Split).
local PART = { "runs", "secs", "kills", "deaths", "gold", "goods", "wipes", "cn", "csecs", "rn", "rw", "rs" }
local function AddPart(parts, upper, i, t, v, feats)
    local p = parts[i]
    for _, k in ipairs(PART) do if (v[k] or 0) ~= 0 then p[k] = (p[k] or 0) + v[k] end end
    for _, k in ipairs(feats or {}) do p.feats[k] = (p.feats[k] or 0) + 1 end
    if i == 2 then upper[t] = true end
end
local function Parts(id, d)
    if d.parts then return d.parts, d.upper or {} end
    local parts, upper = { { feats = {} }, { feats = {} } }, {}
    for _, e in ipairs(d.log or {}) do
        AddPart(parts, upper, ns.DungeonLore.RunHalf(id, e.bosses), e.t, { runs = 1, secs = e.len, kills = e.kills, deaths = e.deaths,
            gold = e.gold, goods = e.goods, wipes = e.wipes, cn = e.clk and not e.farm and (e.len or 0) > 0 and 1, csecs = e.clk and not e.farm and e.len }, e.feats)
    end
    return parts, upper
end

-- The log keeps the last RUNS_KEEP runs, and as many of a farm's: an hour of
-- farming would push out every run you'd want to look back at.
local function TrimLog(d, id)
    local n = { [true] = 0, [false] = 0 }
    for _, e in ipairs(d.log) do local k = e.farm ~= nil n[k] = n[k] + 1 end
    for k, have in pairs(n) do
        for _ = RUNS_KEEP + 1, have do
            for i, e in ipairs(d.log) do if (e.farm ~= nil) == k then LetGo(id, table.remove(d.log, i)) break end end
        end
    end
end

-- Write a finished run into a record. Returns true once it's all in. A farm's
-- run (r.farm, Farm.lua) counts in the totals, the feats and the company, and
-- in none of the dungeon's records: those of its farms are in d.farm.
local function WriteRun(r, R)
    local inside = math.max(0, r.stop - r.t - (r.outSecs or 0))
    local len = Clocked(r)
    local bosses = #(r.bosses or {})
    if r.kind ~= "run" and r.kind ~= "peek" then r.kind0 = r.kind end   -- "party" or "raid"
    local farm = r.farm and ns.Farm and not IsRaid(r.id, r.kind0) and r.farm or nil
    -- (a farm's run may be short and need no boss: a fight will do)
    r.kind = bosses == 0 and (not r.go or inside < PEEK and not farm) and "peek" or "run"
    local coin, items = r.gold or 0, r.goods or 0
    local gold = coin + items
    if not R then return end
    local d = R.dg[r.id]
    if not d then
        d = { name = r.name, runs = 0, kills = 0, deaths = 0, bosses = {}, first = r.t }
        R.dg[r.id] = d
    end
    d.name, d.last = r.name, math.max(d.last or 0, r.t)
    local pulls = PackPulls(r.pullLog)
    if IsRaid(r.id, r.kind0) then
        d.raid = true
        WriteNight(R, r.id, r.name, { t = r.t, stop = r.stop, secs = inside, go = r.go, fight = r.fight, kills = r.kills,
            deaths = r.deaths, wipes = r.wipes, coin = coin, goods = items, bosses = r.bosses or {}, pulls = pulls,
            run = r.kind == "run", roster = r.roster, party = r.party, drops = r.drops, calls = r.calls, bdeaths = r.bdeaths })
    end
    d.first = math.min(d.first or r.t, r.t)
    d.bosses = d.bosses or {}
    local rk, rd = r.kills or 0, r.deaths or 0
    d.kills, d.deaths, d.gold = (d.kills or 0) + rk, (d.deaths or 0) + rd, (d.gold or 0) + gold
    if items > 0 then d.goods = (d.goods or 0) + items end
    d.wipes = (d.wipes or 0) + (r.wipes or 0)
    if r.rolls then
        d.rolls = d.rolls or { n = 0, won = 0, sum = 0 }
        d.rolls.n, d.rolls.sum, d.rolls.won = (d.rolls.n or 0) + (r.rolls.n or 0), (d.rolls.sum or 0) + (r.rolls.sum or 0), (d.rolls.won or 0) + (r.rolls.won or 0)
    end
    d.bwipes, d.bfast = d.bwipes or {}, d.bfast or {}
    for b, n in pairs(r.wiped or {}) do d.bwipes[b] = (d.bwipes[b] or 0) + n end
    d.bdeaths = AddTo(d.bdeaths, r.bdeaths)
    for _, b in ipairs(r.bosses or {}) do
        d.bosses[b.name] = (d.bosses[b.name] or 0) + 1
        if farm then
            if b.dur and b.dur > 0 then ns.Farm.BossTime(d, farm, b.name, b.dur) end
        elseif b.dur and b.dur > 0 and (not d.bfast[b.name] or b.dur < d.bfast[b.name]) then d.bfast[b.name] = b.dur end
    end
    if r.kind == "run" then
        d.runs, d.secs = (d.runs or 0) + 1, (d.secs or 0) + inside
        if len > 0 and not farm then
            d.clk = d.clk or { n = 0, secs = 0 }
            d.clk.n, d.clk.secs = (d.clk.n or 0) + 1, (d.clk.secs or 0) + len
        end
        -- the run itself, for the dungeon's page
        local names = {}
        for _, b in ipairs(r.bosses or {}) do names[#names + 1] = b.name end
        d.log = d.log or {}
        -- the dungeon's own feats (DungeonLore.lua): what this run earned
        local okF, feats = pcall(function()
            -- (a journal run's start is its first kill: five minutes allowed
            -- for the walk in, so a timed feat isn't given on a guess)
            return ns.DungeonLore and ns.DungeonLore.Earned(r.id, { t = r.t - (r.guess and 300 or 0), len = len, bosses = r.bosses,
                deaths = r.unsure and math.max(1, rd) or rd, wipes = r.wipes or 0 }, d)
        end)
        feats = okF and feats or {}
        d.feats = d.feats or {}
        for _, k in ipairs(feats) do
            local e = d.feats[k] or { n = 0, first = r.t }
            e.n, e.first, e.last = e.n + 1, math.min(e.first or r.t, r.t), math.max(e.last or 0, r.t)
            d.feats[k] = e
        end
        local half = not d.raid and ns.DungeonLore and ns.DungeonLore.HALVES[r.id]
        if farm then
            ns.Farm.File(d, farm, { t = r.t, secs = inside, len = len, gold = gold, up = half and ns.DungeonLore.RunHalf(r.id, names) == 2 })
        end
        if half then
            local rl = r.rolls or {}
            d.parts, d.upper = Parts(r.id, d)
            AddPart(d.parts, d.upper, ns.DungeonLore.RunHalf(r.id, names), r.t, { runs = 1, secs = inside, kills = rk, deaths = rd, gold = gold,
                goods = items, wipes = r.wipes, cn = len > 0 and not farm and 1, csecs = not farm and len or 0, rn = rl.n, rw = rl.won, rs = rl.sum }, feats)
        end
        if not d.raid and not d.hist then
            d.hist = {}
            for i, e in ipairs(d.log) do d.hist[i] = HistLine(e) end
        end
        if not d.raid and not farm then AddFull(d, r.id, len, names) end
        d.log[#d.log + 1] = { t = r.t, len = len, clk = farm and not r.vague and ns.Farm.DOORS or CLOCK, door = r.stop - r.t, clear = r.clear, wing = r.wing, farm = farm,
            bosses = names, kills = rk, deaths = rd,
            wipes = r.wipes or not r.journal and 0 or nil, journal = r.journal, gold = gold > 0 and gold or nil, coin = coin > 0 and coin or nil,
            goods = items > 0 and items or nil, party = r.party or {}, drops = r.drops, calls = not d.raid and r.calls or nil, pulls = pulls,
            looted = not d.raid and r.looted or nil,
            feats = #feats > 0 and feats or nil, bdeaths = r.bdeaths and Copy(r.bdeaths) or nil }
        if d.hist then
            d.hist[#d.hist + 1] = HistLine(d.log[#d.log])
            while #d.hist > HIST_KEEP do table.remove(d.hist, farm and ns.Farm.Spare(d) or 1) end
        end
        table.sort(d.log, function(a, b) return (a.t or 0) < (b.t or 0) end)
        TrimLog(d, r.id)
        if r.clear then d.cleared = true end
        if not d.raid and not farm then Fast(d, r.id, len, r.t, names, nil, r.journal) end
        -- companions: the party at the last boss (a run can close half an hour
        -- after you left, in another group by then)
        if bosses > 0 then
            for _, m in ipairs(r.party or {}) do
                local e = R.mates[m.name] or { n = 0 }
                e.n, e.class, e.guild, e.last = e.n + 1, m.class or e.class, m.guild or e.guild, math.max(e.last or 0, r.t)
                R.mates[m.name] = e
            end
        end
        -- runs of note: fastest (with a boss), longest, hardest (most falls)
        local note = { t = r.t, dg = r.id, len = len, deaths = rd }
        local N = farm and {} or R.notes
        if r.clear and not d.raid and len > 0 and (not N.fast or N.fast.old or len < N.fast.len) then N.fast = note end
        if not N.long or len > N.long.len then N.long = note end
        if rd > 0 and (not N.hard or rd > (N.hard.deaths or 0)) then N.hard = note end
    end
    return true
end

-- File a finished run. Anything that goes wrong puts the record back as it
-- was and keeps the run in db.runsHeld, to be tried again at the next login:
-- a run is never dropped (an error here lost Joe's Dec 17 Scholomance).
local HELD_KEEP = 20
local function FileRun(r)
    local R = Rec()
    local dg, mates, notes, raids
    if R then dg, mates, notes, raids = Copy(R.dg[r.id]), Copy(R.mates), Copy(R.notes), R.raids and Copy(R.raids) end
    r.party = r.party or {}   -- whoever you're with by now wasn't there
    local ok, done = pcall(WriteRun, r, R)
    if not (ok and done) then
        if R then R.dg[r.id], R.mates, R.notes, R.raids = dg, mates, notes, raids end
        if not ok and ns.Debug then ns.Debug("Deeds run held: " .. tostring(done)) end
        return false
    end
    if r.kind == "run" then Add("runs", 1, r.z) end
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
        local bosses = #(r.bosses or {})
        deed.stop, deed.kind, deed.kills, deed.deaths = r.stop, r.kind, r.kills or 0, r.deaths or 0
        deed.bosses, deed.farm = bosses, r.farm
        deed.last = bosses > 0 and r.bosses[bosses].name or nil
    end
    return true
end

---------------------------------------------------------------- what a boss had

-- What you take off a boss's corpse with no roll for it (3.12.0; alone,
-- nothing is ever rolled for). A loot window says which corpse each slot is
-- from; its rows are written down as it opens (autoloot can empty it at once),
-- and an item counts when the bags gain it, so what's left behind doesn't. The
-- corpse must be one of the dungeon's bosses. Its name can be hidden, in
-- combat above all: then the item waits until you're out of it, and if there is
-- still no name, a boss that died within SOON before has it, green or better
-- only, since a trash mob's cloth would look the same.
local LATE, SOON, LOOTED_KEEP = 5, 60, 60
local corpses, windows, nameless = {}, 0, {}   -- corpses: "guid:item ID" -> a row of a window

local function ItemID(link) return link and tonumber(link:match("item:(%d+)")) end

-- The boss a corpse was; false: something else; nil: the client won't say.
local function CorpseOf(guid, r)
    if not guid then return nil end
    local kind = guid:match("^%a+")
    if kind ~= "Creature" and kind ~= "Vehicle" then return false end
    local name = Str(Get(UnitNameFromGUID, guid))
    for _, u in ipairs({ "target", "mouseover", "softinteract", "npc" }) do
        if not name and Str(Get(UnitGUID, u)) == guid then name = Str(Get(UnitName, u)) end
    end
    if not name or name == "" or name == UNKNOWNOBJECT then return nil end
    return ns.DungeonLore.CorpseBoss(r.id, r.name, name, r.bosses) or false
end

local function KeepLooted(r, e, boss)
    local id = ItemID(e.link)
    for _, d in ipairs(r.drops or {}) do
        if d.me and d.boss == boss and ItemID(d.item) == id then return end   -- it was won on a roll
    end
    r.looted = r.looted or {}
    for _, x in ipairs(r.looted) do
        if x.boss == boss and ItemID(x.item) == id then x.count = (x.count or 1) + e.n return end
    end
    if #r.looted >= LOOTED_KEEP then return end
    r.looted[#r.looted + 1] = { item = e.link, q = e.q, boss = boss, t = e.t, count = e.n > 1 and e.n or nil }
end

-- Each item just taken, to its boss. all: the run is ending, no more waiting.
local function NameLooted(all)
    if #nameless == 0 then return end
    local wait, list = not all and Get(InCombatLockdown), nameless
    nameless = {}
    table.sort(list, function(a, b) return a.at < b.at end)
    for _, e in ipairs(list) do
        local boss = e.run == run and CorpseOf(e.guid, run)
        if boss == nil and wait then nameless[#nameless + 1] = e
        elseif boss == nil and (e.q or 0) >= 2 then
            for _, b in ipairs(run.bosses) do if b.t <= e.t and e.t - b.t <= SOON then boss = b.name end end
        end
        if boss then KeepLooted(run, e, boss) end
    end
end

local function LootWindow()
    if not run or IsRaid(run.id, run.kind) or type(GetLootSourceInfo) ~= "function" then return end
    if not corpses.open then corpses.open, windows = true, windows + 1 end
    local now = {}
    for i = 1, tonumber(Get(GetNumLootItems)) or 0 do
        local link = Str(Get(GetLootSlotLink, i))
        local id = ItemID(link)
        local ok, _, _, count, _, q, locked = pcall(GetLootSlotInfo, i)
        count = ok and not Secret(count) and tonumber(count) or 1
        q = tonumber(link and link:match("|cnIQ(%d)")) or ok and not Secret(q) and tonumber(q)
            or id and C_Item and tonumber(Get(C_Item.GetItemQualityByID, id)) or nil
        -- (a locked slot is being rolled for)
        if id and q ~= 0 and not (ok and not Secret(locked) and locked == true) then
            -- one slot can hold several corpses' worth: guid, how many, guid, how many...
            local from = { pcall(GetLootSourceInfo, i) }
            local two = not Secret(from[4]) and from[4] ~= nil
            for k = 2, two and 20 or 2, 2 do
                local guid, n = Str(from[1] and from[k] or nil), from[k + 1]
                if k > 2 and not guid then break end
                local key = (guid or "?" .. windows) .. ":" .. id
                now[key] = now[key] or { guid = guid, id = id, link = link, q = q, n = 0, at = windows * 100 + i }
                now[key].n = now[key].n + (two and not Secret(n) and tonumber(n) or count)
            end
        end
    end
    for key, s in pairs(now) do
        local c = corpses[key] or { guid = s.guid, id = s.id, link = s.link, q = s.q, at = s.at, seen = 0, got = 0 }
        corpses[key] = c
        c.seen, c.window, c.till = math.max(c.seen, c.got + s.n), windows, nil
    end
end

local function LootClosed()
    corpses.open = nil
    for _, c in pairs(corpses) do if not c.till then c.till = GetTime() + LATE end end   -- the bags can lag behind
end

-- The bags gained n of this item: off which corpse, the newest window first.
-- NameLooted comes after, once for all that came in together.
local function Took(id, n, target)
    if not run or target ~= run then return end
    local rows = {}
    for key, c in pairs(corpses) do
        if key ~= "open" and c.id == id and c.got < c.seen and (not c.till or GetTime() <= c.till) then rows[#rows + 1] = c end
    end
    table.sort(rows, function(a, b) return a.window > b.window end)
    for _, c in ipairs(rows) do
        local k = math.min(n, c.seen - c.got)
        if k > 0 then
            c.got, n = c.got + k, n - k
            nameless[#nameless + 1] = { run = run, guid = c.guid, link = c.link, q = c.q, n = k, t = time(), at = c.at }
        end
    end
end

-- All of it goes through here: whatever goes wrong with this list, the gold,
-- the rolls and the run's end carry on.
local function Aside(fn, ...)
    local ok, err = pcall(fn, ...)
    if not ok and ns.Debug then ns.Debug("Deeds boss loot: " .. tostring(err)) end
end

---------------------------------------------------------------- the open run

-- The open run, in the character's file and (the same table) in its record.
local function SetRun(r)
    run, db.run = r, r
    local R = Rec()
    if R then R.open = r end
end

local function CloseRun()
    local r = run
    if not r then return end
    Aside(NameLooted, true)
    corpses, nameless = {}, {}
    SetRun(nil)
    -- out of the door: when you left; logged out inside: the last time seen there
    r.stop = r.out or (r.away and (r.seen or r.t)) or time()
    r.away, r.seen, r.left, r.back, r.again = nil, nil, nil, nil, nil
    r.with, r.door, r.regroup, r.down = nil, nil, nil, nil
    if not FileRun(r) then
        db.runsHeld = db.runsHeld or {}
        db.runsHeld[#db.runsHeld + 1] = r
        while #db.runsHeld > HELD_KEEP do table.remove(db.runsHeld, 1) end
    end
end

-- A character's record as the journal and the sharing read it: the run still
-- open counted as if it had just ended, and a raid by its nights instead of
-- its visits. The record itself isn't touched.
function Deeds.View(R)
    local V = {}
    for k, v in pairs(R) do V[k] = v end
    V.dg = {}
    for id, d in pairs(R.dg or {}) do V.dg[id] = d end
    local o = type(R.open) == "table" and R.open.id and R.open
    if o then
        local r = Copy(o)
        r.stop = r.out or (o == run and time()) or r.seen or r.t
        r.party = r.party or {}
        r.vague = r.vague or not r.out or nil      -- (not out yet: no time of it is a best)
        V.dg[r.id], V.mates, V.notes, V.raids = Copy(V.dg[r.id]), Copy(R.mates or {}), Copy(R.notes or {}), Copy(R.raids)
        local ok, done = pcall(WriteRun, r, V)
        local d = V.dg[r.id]
        if not (ok and done) then
            V.dg[r.id], V.mates, V.notes, V.raids = (R.dg or {})[r.id], R.mates, R.notes, R.raids
        elseif r.kind == "run" and d.log and #d.log > 0 then
            d.log[#d.log].open = true
            local X = V.raids and V.raids[r.id]
            if X and #X.log > 0 then X.log[#X.log].open = true end
        end
    end
    if ns.Farm then ns.Farm.Fold(V, R) end
    for id, X in pairs(V.raids or {}) do
        local was = V.dg[id] or {}
        local d = { raid = true, name = X.name, runs = X.nights, secs = X.secs, kills = X.kills, deaths = X.deaths, wipes = X.wipes,
            gold = X.gold, goods = X.goods, first = X.first, last = X.last, rolls = was.rolls, bosses = {}, bwipes = {}, bfast = {}, log = {} }
        for _, b in pairs(X.bosses) do
            if b.n > 0 then d.bosses[b.name] = b.n end
            if b.wipes > 0 then d.bwipes[b.name] = b.wipes end
            d.bfast[b.name] = b.best
            if b.deaths then d.bdeaths = d.bdeaths or {} d.bdeaths[b.name] = b.deaths end
        end
        for i, n in ipairs(X.log) do
            local names = {}
            for k, b in ipairs(n.bosses) do names[k] = b.name end
            d.log[i] = { raid = true, open = n.open, clk = CLOCK, t = n.t, len = n.go and math.max(0, n.fight - n.go) or n.len or 0, bosses = names,
                kills = n.kills, deaths = n.deaths, wipes = n.wipes, gold = n.gold, coin = n.coin, goods = n.goods,
                party = n.party, roster = n.roster, drops = n.drops, calls = n.calls, pulls = n.pulls,
                secs = n.secs, stop = n.stop, fell = n.bosses, bdeaths = n.bdeaths }
        end
        V.dg[id] = d
    end
    return V
end

-- One instance's record as its two halves' (each of the same shape; nil for
-- one never seen). Boss kills say exactly which half they were in. So do
-- the runs in d.parts; the older ones only have their totals together: as
-- many are the second's as its bosses fell, the rest are the first's, and
-- their time is shared by how long each half takes (its fastest run at
-- least), everything else by that time. guess: such a share is in it.
function Deeds.Halves(id, d)
    local DL = ns.DungeonLore
    local parts, upper = Parts(id, d)
    local H, met, left = { {}, {} }, { 0, 0 }, {}
    for i, h in ipairs(H) do
        h.name, h.first, h.last, h.bosses, h.log, h.feats = DL.BY[DL.HALVES[id][i]].name, d.first, d.last, {}, {}, {}
        h.fast, h.full = {}, {}
    end
    local function Sort(key)
        for b, n in pairs(d[key] or {}) do
            local h = H[DL.HalfOf(id, b) or 1]
            h[key] = h[key] or {}
            h[key][b] = n
        end
    end
    for _, key in ipairs({ "bosses", "bwipes", "bfast", "bdeaths" }) do Sort(key) end
    for i, h in ipairs(H) do for _, n in pairs(h.bosses) do met[i] = math.max(met[i], n) end end
    for _, e in ipairs(d.log or {}) do
        local log = H[DL.RunHalf(id, e.bosses)].log
        log[#log + 1] = e
    end
    for _, s in ipairs(d.hist or {}) do
        local h = H[upper[tonumber(tostring(s):match("^%d+"))] and 2 or 1]
        h.hist = h.hist or {}
        h.hist[#h.hist + 1] = s
    end
    local fulls = Fulls(id, d)
    for i, h in ipairs(H) do
        h.farm = ns.Farm and ns.Farm.Half(d.farm, i, function(b) return DL.HalfOf(id, b) end)
        h.full.all = fulls["w" .. i]
        local f = d.fast and d.fast["w" .. i]
        if f then h.fast.all, h.best, h.bestOld = f, f.len, f.old end
    end
    -- the runs and figures d.parts doesn't have
    local all = { runs = d.runs, secs = d.secs, kills = d.kills, deaths = d.deaths, gold = d.gold, goods = d.goods, wipes = d.wipes,
        cn = d.clk and d.clk.n, csecs = d.clk and d.clk.secs, rn = d.rolls and d.rolls.n, rw = d.rolls and d.rolls.won, rs = d.rolls and d.rolls.sum }
    for _, k in ipairs(PART) do left[k] = math.max(0, (all[k] or 0) - (parts[1][k] or 0) - (parts[2][k] or 0)) end
    local r2 = math.min(left.runs, math.max(0, met[2] - (parts[2].runs or 0)))
    local r1 = left.runs - r2
    local guess = r1 > 0 and r2 > 0
    local share = r2 > 0 and 1 or 0
    if guess then
        local a, b = r1 * (H[1].best or 0), r2 * (H[2].best or 0)
        local spare = left.secs - a - b
        if spare >= 0 then share = left.secs > 0 and (b + spare * r2 / left.runs) / left.secs or r2 / left.runs
        else share = b / (a + b) end
    elseif left.runs == 0 then
        share = (parts[2].secs or 0) / math.max(1, (parts[1].secs or 0) + (parts[2].secs or 0))
    end
    for i, h in ipairs(H) do
        local p = parts[i]
        for _, k in ipairs(PART) do
            local two = math.floor(left[k] * share + 0.5)
            if k == "runs" then two = r2 elseif guess and (k == "cn" or k == "csecs") then two, left[k] = 0, 0 end
            local v = (p[k] or 0) + (i == 2 and two or left[k] - two)
            h[k] = all[k] and v or nil
        end
        if h.cn and h.cn > 0 then h.clk = { n = h.cn, secs = h.csecs } end
        if h.rn then h.rolls = { n = h.rn, won = h.rw, sum = h.rs } end
        h.cn, h.csecs, h.rn, h.rw, h.rs = nil, nil, nil, nil, nil
        h.guess = guess or nil
    end
    -- a feat of one half is that half's; "Untouched" and "Clean sweep" of a
    -- run nobody can place go to the half with more of those runs
    for k, e in pairs(d.feats or {}) do
        local n = { parts[1].feats[k] or 0, parts[2].feats[k] or 0 }
        local only
        for i = 1, 2 do for _, f in ipairs(DL.BY[DL.HALVES[id][i]].feats) do if f.key == k then only = i end end end
        if only then n[only], n[3 - only] = e.n or 0, 0
        else local i = r2 > r1 and 2 or 1 n[i] = n[i] + math.max(0, (e.n or 0) - n[1] - n[2]) end
        for i = 1, 2 do if n[i] > 0 then H[i].feats[k] = { n = n[i], first = e.first, last = e.last } end end
    end
    -- a best that's only one number (a shared record) belongs to whichever half was seen
    for i, h in ipairs(H) do
        if not h.best and d.best and not next(d.fast or {}) and (H[3 - i].runs or 0) == 0 then h.best, h.bestOld = d.best, d.bestOld end
    end
    return (H[1].runs or 0) > 0 and H[1] or next(H[1].bosses) and H[1] or nil, ((H[2].runs or 0) > 0 or next(H[2].bosses)) and H[2] or nil
end
-- A view (Deeds.View) with every such instance as its halves; the view's own
-- table changes, the record doesn't.
function Deeds.Split(V)
    for id, half in pairs(ns.DungeonLore and ns.DungeonLore.HALVES or {}) do
        local d = V.dg[id]
        if d then
            V.dg[id], V.dg[half[1]], V.dg[half[2]] = nil, Deeds.Halves(id, d)
            if not V.dg[half[1]] and not V.dg[half[2]] then V.dg[half[1]] = d end
        end
    end
    return V
end

-- Once a character: the raid visits recorded before raids had their own
-- record become nights. Boss times and encounter IDs come from the deeds,
-- the roster from who rolled. The visits stay in dg.
local function OldRaids()
    local R = Rec()
    if not R or R.raidsFrom then return end
    local was = R.raids and Copy(R.raids)
    local ok, err = pcall(function()
        for id, d in pairs(R.dg) do
            if IsRaid(id) then
                d.raid = true
                for _, e in ipairs(d.log or {}) do
                    local stop = e.t + math.max(e.door or 0, e.len or 0)
                    local bosses, roster = {}, {}
                    for _, name in ipairs(e.bosses or {}) do
                        local b = { name = name }
                        for _, x in ipairs(db.deeds) do
                            if x.k == "boss" and x.dg == id and x.name == name and x.t >= e.t and x.t <= stop + 60 then b.enc, b.t = x.enc, x.t end
                        end
                        bosses[#bosses + 1] = b
                    end
                    for _, x in ipairs(e.drops or {}) do
                        for _, who in ipairs(x.all or {}) do
                            local n, c = who:match("^([^;]+);([^;]*)")
                            if n then roster[n] = c end
                        end
                    end
                    WriteNight(R, id, d.name, { t = e.t, stop = stop, secs = e.door or e.len, len = e.len, kills = e.kills, deaths = e.deaths,
                        wipes = e.wipes, coin = e.coin or (not e.goods and e.gold) or nil, goods = e.goods, bosses = bosses, run = true,
                        roster = next(roster) and roster or nil, party = e.party, drops = e.drops })
                end
                local X = R.raids and R.raids[id]
                if X then
                    for name, n in pairs(d.bwipes or {}) do RaidBoss(X, nil, name).wipes = n end
                    for name, s in pairs(d.bfast or {}) do RaidBoss(X, nil, name).best = s end
                end
            end
        end
    end)
    if ok then R.raidsFrom = time()
    else
        R.raids = was
        if ns.Debug then ns.Debug("Deeds raids: " .. tostring(err)) end
    end
end

-- At login: runs that couldn't be filed get another try.
local function FileHeld()
    local held = db.runsHeld
    if type(held) ~= "table" then return end
    db.runsHeld = nil
    for _, r in ipairs(held) do
        if not FileRun(r) then
            db.runsHeld = db.runsHeld or {}
            db.runsHeld[#db.runsHeld + 1] = r
        end
    end
end

-- A door whose run was never filed (a build before 3.10.5 lost it), with
-- nothing written down before the next one: a look in, not a run.
local function LostDoors()
    for i, d in ipairs(db.deeds) do
        local after = db.deeds[i + 1]
        if d.k == "run" and not d.kind and not d.stop and after and after.k == "run" and not (run and run.t == d.t) then
            local held = false
            for _, r in ipairs(db.runsHeld or {}) do if r.t == d.t then held = true end end
            if not held then d.kind = "peek" end
        end
    end
end

-- Once a character: the runs the Forever Dungeon Journal saw and Warpath
-- didn't (from before Warpath kept runs, or lost since) join the record. Its
-- file is only read. All or nothing: an error leaves the record as it was.
local function TakeJournal()
    local R = Rec()
    if not R or R.journal or not ns.OldJournal then return end
    local list = ns.OldJournal.Read()
    if not list then return end
    -- does Warpath have this run already? (and is its time there only rough:
    -- from the door, or an estimate)
    local function Had(r)
        local d = R.dg[r.id]
        for _, e in ipairs(d and d.log or {}) do
            if e.t <= r.stop and e.t + math.max(e.door or 0, e.len or 0) >= r.go then return true, not e.clk end
        end
        for _, x in ipairs(db.deeds) do
            if x.k == "run" and x.dg == r.id and x.kind == "run" and x.stop and x.t <= r.stop and x.stop >= r.go then
                return true, d ~= nil and #(d.log or {}) == 0
            end
        end
        for _, h in ipairs(db.runsHeld or {}) do if h.id == r.id and h.t <= r.stop and (h.stop or h.t) >= r.go then return true end end
        if run and run.id == r.id and run.t <= r.stop then return true end
        -- too long ago for the deeds still kept, and Warpath had runs here by then: can't tell
        local since = DeedsSince()
        return since and r.go < since and d and d.first and r.go >= d.first or false
    end
    local dg, mates, notes = Copy(R.dg), Copy(R.mates), Copy(R.notes)
    local n, first, last, doors = 0, nil, nil, {}
    local ok, err = pcall(function()
        for _, r in ipairs(list) do
            local had, rough = Had(r)
            if had and rough and not IsRaid(r.id) then   -- the journal's time is the better one
                local names = {}
                for i, b in ipairs(r.bosses) do names[i] = b.name end
                AddFull(R.dg[r.id], r.id, Clocked(r), names)
                Fast(R.dg[r.id], r.id, Clocked(r), r.t, names, nil, true)
            elseif not had and not IsRaid(r.id) then
                -- a run whose door Warpath wrote down but whose end it lost (Joe's Dec 17 Scholomance)
                local door
                for _, d in ipairs(db.deeds) do
                    if d.k == "run" and d.dg == r.id and not d.stop and d.t <= r.go and r.go - d.t <= RESUME then door = d end
                end
                if door then r.t, r.guess = door.t, nil end
                if WriteRun(r, R) and r.kind == "run" then
                    n, first, last = n + 1, math.min(first or r.t, r.t), math.max(last or 0, r.t)
                    if door then doors[#doors + 1] = { door, r } end
                end
            end
        end
    end)
    if not ok then
        R.dg, R.mates, R.notes = dg, mates, notes
        if ns.Debug then ns.Debug("Dungeon Journal runs: " .. tostring(err)) end
        return
    end
    R.journal = { t = time(), runs = n, first = first, last = last }
    for _, x in ipairs(doors) do
        local d, r = x[1], x[2]
        d.stop, d.kind, d.kills, d.deaths, d.bosses = r.stop, "run", r.kills, r.deaths, #r.bosses
        d.last = #r.bosses > 0 and r.bosses[#r.bosses].name or nil
        local z = d.z and db.zstat[d.z]
        if z then z.runs = (z.runs or 0) + 1 end
    end
    if n == 0 then return end
    if ns.Mugs and ns.Mugs.OldRuns then pcall(ns.Mugs.OldRuns) end
    C_Timer.After(8, function()
        ns.Print(("%d older dungeon run%s added from your Dungeon Journal (%s to %s)."):format(n, n == 1 and "" or "s",
            date("%b %d", first), date("%b %d", last)))
    end)
end

-- Once a character (3.10.6): the times of the runs its Dungeon Journal knows,
-- worked out again. 3.10.5 took two copies logged as one for one long run
-- (OldJournal, Copies), and Upper Spire waited for a boss nobody reports.
-- With them come the full clears the log let go. Only Fastest and its average
-- change; a fastest that goes is kept in d.fastWas.
local function JournalTimes()
    local R = Rec()
    if not R or R.timesFrom or not R.journal or not ns.OldJournal then return end
    local list = ns.OldJournal.Read()
    if not list then return end
    local was, mugs = Copy(R.dg), type(db.mugs) == "table" and type(db.mugs.n) == "table" and type(db.mugs.n.best) == "table" and db.mugs.n.best
    local ok, err = pcall(function()
        local by = {}
        for _, r in ipairs(list) do by[r.id] = by[r.id] or {} table.insert(by[r.id], r) end
        for id, runs in pairs(by) do
            local d = R.dg[id]
            if type(d) == "table" and not d.raid and not IsRaid(id) then
                -- Warpath's own times stand: its log's, and a fastest the log let go
                local own, had = {}, {}   -- (a farm's run too, so that the journal's isn't taken for another; without its time)
                for _, e in ipairs(d.log or {}) do
                    if e.clk and not e.journal and (e.len or 0) > 0 then own[#own + 1] = { t = e.t, stop = e.t + math.max(e.door or 0, e.len), len = e.len, bosses = not e.farm and e.bosses or nil } had[e.t] = true end
                end
                local fast = d.fast or {}
                d.fast, d.full = {}, {}
                for key, f in pairs(fast) do
                    if f.old then d.fast[key] = f
                    elseif not f.journal and not had[f.t] then
                        own[#own + 1] = { t = f.t, stop = f.t + f.len }
                        d.fast[key], d.full[key] = f, { n = 1, secs = f.len }
                    end
                end
                for _, e in ipairs(own) do if e.bosses then AddFull(d, id, e.len, e.bosses) Fast(d, id, e.len, e.t, e.bosses) end end
                for _, r in ipairs(runs) do
                    local mine
                    for _, e in ipairs(own) do if e.t <= r.stop and e.stop >= r.go then mine = true end end
                    if not mine then
                        local names = {}
                        for i, b in ipairs(r.bosses) do names[i] = b.name end
                        AddFull(d, id, Clocked(r), names)
                        Fast(d, id, Clocked(r), r.t, names, nil, true)
                    end
                end
                Best(d)
                for key, f in pairs(fast) do
                    local now = d.fast[key]
                    if not now or now.len ~= f.len then d.fastWas = d.fastWas or {} d.fastWas[key] = f end
                    if mugs and mugs[id .. key] == f.len then mugs[id .. key] = now and now.len or nil end
                end
            end
        end
    end)
    if not ok then
        R.dg = was
        if ns.Debug then ns.Debug("Dungeon Journal times: " .. tostring(err)) end
        return
    end
    R.timesFrom = 1
end

-- Out of the door and not back in time, or done: the run is over. Released
-- after the end boss, you're on your way back to the loot: still that run.
-- Farming, a copy only you can reset, and haven't, stays open too: back in
-- after the end boss carries on with it (2026-12-30 15:22, his Zul'Farrak).
local function Over(r)
    return r.out and ((r.done and not r.deadOut and not (ns.Farm and ns.Farm.Same(r))) or time() - r.out > RESUME)
end
-- The farm has stopped (Farm.lua): a run it kept open is over now.
function Deeds.Settle() if run and Over(run) then CloseRun() end end

local function IsDeadOrGhost()
    return UnitIsDeadOrGhost and Get(UnitIsDeadOrGhost, "player") == true or false
end

local function InferKind(r)
    if not r then return nil end
    if r.kind == "party" or r.kind == "raid" then return r.kind end
    local d = type(r.diff) == "string" and r.diff:lower() or ""
    if d:find("raid", 1, true) or d:find("40", 1, true) or d:find("20", 1, true) then
        return "raid"
    end
    return "party"
end

local function IsInsideAny()
    if not IsInInstance then return false, nil end
    local ok, inside, kind = pcall(IsInInstance)
    if not ok or Secret(inside) or Secret(kind) then return false, nil end
    return inside == true, kind
end

-- Active dungeon/raid run bucket: while inside, or while spirit-running back
-- to a run you died inside. When you stepped out alive, loot/coin/rolls go to world.
local function RunTarget()
    if run and (not run.out or run.deadOut) then return run end
    if not (ns.S and ns.S.inInstance) then return world end
end

local function RefreshInstanceHUDs()
    if ns.HudInstance and ns.HudInstance.Refresh then pcall(ns.HudInstance.Refresh) end
    if ns.S and ns.S.hud then
        local hide = ns.HideWarTable and ns.HideWarTable() or (ns.S.inInstance and true or false)
        ns.S.hud:SetShown(ns.cfg and ns.cfg.hudShown and not hide or false)
    end
    if ns.UpdateHUD then pcall(ns.UpdateHUD) end
end

-- run.vague: when you came in or went out isn't known for sure (you woke up
-- inside, or logged out there), so a farm's run is no best time.
local waking = false      -- the game is loading: you're not walking through a door
local function OpenRun(inst)
    if run and run.id == inst.id and not Over(run) then
        -- back in (a release after a wipe, a hearth to repair): the same run,
        -- and the time outside stays on its clock
        local out = run.out
        if run.out then
            local met = false
            for name in pairs(run.with or {}) do if not (ns.IsMe and ns.IsMe(name)) then met = true end end
            -- (not if you're still waiting to see who's here from the last time in)
            if met and not run.door then
                local left = run.left
                run.left = nil
                local was = Copy(run)
                run.left, run.door = left, { was = was, t = time() }
            end
            run.outSecs, run.out = (run.outSecs or 0) + math.max(0, time() - run.out), nil
            if run.left and not run.back then run.back = time() end
        end
        if not run.kind and inst.kind then run.kind = inst.kind end
        if not IsDeadOrGhost() then run.deadOut = nil end
        if ns.Farm and out then ns.Farm.Entered(run, true) end
        ResetBagSnap()
        return
    end
    if run then CloseRun() end
    run = { t = time(), id = inst.id, kind = inst.kind, name = inst.name, diff = inst.diff, z = outside,
        bosses = {}, kills = 0, deaths = 0, looted = {}, vague = waking or nil }
    Deed({ k = "run", t = run.t, z = outside, dg = inst.id, name = inst.name, diff = inst.diff })
    SetRun(run)
    if ns.Farm then
        ns.Farm.Door(run.id, run.t)
        ns.Farm.Entered(run)
    end
    ResetBagSnap()
    if ns.HudInstance and ns.HudInstance.Refresh then pcall(ns.HudInstance.Refresh) end
    if (inst.kind == "party" or inst.kind == "raid") and ns.HudRolls and ns.HudRolls.OnNewRun then
        pcall(ns.HudRolls.OnNewRun, inst.kind)
    end
end

-- Leaving alive keeps the run as it stood (run.left), in case the next time
-- in is a new copy of the dungeon (NewCopy). A ghost only comes back.
local function Leave()
    if not run.party then
        local party = Mates()
        if #party > 0 then run.party = party end
    end
    run.out = run.away and (run.seen or run.t) or time()
    run.vague = run.vague or run.away or nil
    if ns.Farm and not run.away then
        ns.Farm.Left(run.id)
        ns.Farm.Touch()
    end
    if not IsDeadOrGhost() then run.deadOut = nil end   -- died, but walked out alive
    if not run.deadOut then
        run.left, run.back, run.again = nil, nil, nil
        run.left = Copy(run)
        -- what's done so far goes to the guild and allies; the finished run
        -- replaces it
        if #run.bosses > 0 and not Over(run) and ns.DgShare then ns.DgShare.Announce(5) end
    end
end

local function Minus(now, was)
    local d = (now or 0) - (was or 0)
    return d ~= 0 and d or nil
end
local function MinusRolls(now, was)
    if not now then return nil end
    was = was or {}
    local b = { n = Minus(now.n, was.n) or 0, won = Minus(now.won, was.won) or 0, sum = Minus(now.sum, was.sum) or 0 }
    for _, k in ipairs({ "need", "greed" }) do if now[k] then b[k] = MinusRolls(now[k], was[k]) end end
    return b.n > 0 and b or nil
end
local function Tail(list, t)
    local out = {}
    for _, e in ipairs(list or {}) do if e.t and e.t >= t then out[#out + 1] = e end end
    return out
end

-- One run turns out to be two: `was`, the run as it stood when the first
-- ended, is filed, and what came since `t` is the new run (go: its first fight).
local function Cut(was, t, go)
    local r = run
    Aside(NameLooted, true)
    local new = { t = t, id = r.id, kind = r.kind, name = r.name, diff = r.diff, z = r.z, go = go, fight = go and r.fight,
        bosses = Tail(r.bosses, t), pullLog = Tail(r.pullLog, t), kills = Minus(r.kills, was.kills) or 0,
        deaths = Minus(r.deaths, was.deaths) or 0, wipes = Minus(r.wipes, was.wipes), gold = Minus(r.gold, was.gold),
        goods = Minus(r.goods, was.goods), market = Minus(r.market, was.market), rolls = MinusRolls(r.rolls, was.rolls),
        outSecs = Minus((r.outSecs or 0) - math.max(0, t - was.out), was.outSecs), seen = r.seen, deadOut = r.deadOut }
    for b, n in pairs(r.wiped or {}) do
        local more = Minus(n, was.wiped and was.wiped[b])
        if more then new.wiped = new.wiped or {} new.wiped[b] = more end
    end
    for i = #(was.drops or {}) + 1, #(r.drops or {}) do
        new.drops = new.drops or {}
        new.drops[#new.drops + 1] = r.drops[i]
    end
    local calls = Tail(r.calls, t)
    new.calls = #calls > 0 and calls or nil
    new.looted = r.looted and Tail(r.looted, t)
    if #new.bosses > 0 then new.party = r.party end
    for _, b in ipairs(new.bosses) do
        if r.kind ~= "raid" and ns.DungeonLore and ns.DungeonLore.IsEnd(r.id, r.name, b.name) then
            new.clear, new.wing = true, b.name
        end
    end
    new.roster = r.roster
    if ns.Farm then
        ns.Farm.Cut(was, new, r.farm)
        ns.Farm.Door(new.id, t, true)
    end
    run = was
    CloseRun()
    SetRun(new)
    -- its deed, in its place: before the bosses it has already killed
    local at = #db.deeds + 1
    while at > 1 and db.deeds[at - 1].t > t do at = at - 1 end
    table.insert(db.deeds, at, { k = "run", t = t, z = new.z, dg = new.id, name = new.name, diff = new.diff })
end

-- A boss dead before you last left stands again: somebody reset the dungeon,
-- and only the one who resets it is told. Without this, runs back to back that stop
-- short of the end boss are one long run (8 of 14 in Joe's own LBRS, ZF and
-- SFK history). The run as it stood at the door is filed; what came since the
-- way back in is the new run.
local function NewCopy(name)
    local was, r = run and run.left, run
    if not (was and r.back) then return end
    local dead = false
    for _, b in ipairs(was.bosses or {}) do if b.name == name then dead = true break end end
    if not dead then return end
    Cut(was, r.back, r.again)
end

-- Another group is another copy of the dungeon, whatever the clock says (Joe,
-- 2026-12-29: his Upper Spire run went on in the next group's, wipes, time and
-- all). run.with: everyone met in the run. Settled once you're back in: nobody
-- of them is there, or you left that group (run.regroup) and fewer than half
-- of this one are. One old face in a group you never left is the same run.
-- Until there's a whole group to look at, run.door keeps how it stood.
local function With()
    if not run or run.out or run.door then return end
    run.with = Roster(run.with or {})
end
local function OtherGroup()
    local door = run and not run.out and run.door
    if not door then return end
    local now, n, kept, old = Roster({}), 0, 0, door.was.with
    for name in pairs(now) do if not (ns.IsMe and ns.IsMe(name)) then n = n + 1 if old[name] then kept = kept + 1 end end end
    local size = GetNumGroupMembers and Get(GetNumGroupMembers) or 0
    if n == 0 or n < size - 1 then return end   -- alone so far, or names still to come
    run.door = nil
    if kept == 0 or (run.regroup and kept * 2 < n) then
        Cut(door.was, door.t, run.fight and run.fight >= door.t and (door.go or run.fight) or nil)
        run.roster = nil
        RefreshInstanceHUDs()
    end
    run.regroup = nil
    With()
end

local function Where()
    local inst, hidden = Instance()
    if hidden then return end
    if inst then OpenRun(inst) OtherGroup() With()
    else
        if run and not run.out then Leave() end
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
        if run.back then run.again = run.again or t end
        if run.door then run.door.go = run.door.go or t end
    end
    if ns.Farm then ns.Farm.Touch() end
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

-- An item called for /rolls (HudRolls.lua, "Called items"), kept with the run
-- it was called in: run.calls = { { t, item, q, boss, winner, wclass, me,
-- roll (yours), n (how many rolled), all = { "name;class;roll;top;ties" } } },
-- the leading roll first. Apart from run.drops, and in no roll count: an item
-- traded on has no known winner, and winner stays nil. e.t (the first roll)
-- and the item say which one it is; each roll and the hand-out update it.
-- What the master looter hands out without a /roll is one too, with n = 0; no
-- winner when they took it themselves, as they may trade it on.
Deeds.GIVEN = 5     -- an item more people got than this is everybody's (a badge)
function Deeds.OnCall(e)
    if not run then return end
    local at, same, held = nil, 0, nil
    for i, c in ipairs(run.calls or {}) do
        if c.t == e.t and c.item == e.item and c.n > 0 and e.n > 0 then at = i end
        if c.item == e.item and c.n == 0 then
            same = same + 1
            if not c.winner then held = i end
        end
    end
    if e.n == 0 and same > Deeds.GIVEN then return end
    -- taken by the master looter, and now rolled for or handed on
    if held and not at and (e.n > 0 or e.winner) then table.remove(run.calls, held) end
    if at then
        e.boss = run.calls[at].boss
        run.calls[at] = e
    elseif RunTarget() == run then
        local last = run.bosses[#run.bosses]
        -- (long after the last boss, what's handed out fell from something else)
        e.boss = last and (e.n > 0 or e.t - (last.t or 0) <= 600) and last.name or nil
        run.calls = run.calls or {}
        run.calls[#run.calls + 1] = e
        while #run.calls > 200 do table.remove(run.calls, 1) end
    end
end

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
    local rollQ
    local dropTarget = RunTarget()
    if dropTarget == world then EnsureWorld() end
    if dropTarget then
        local item = Str(drop.itemHyperlink)
        local q = item and tonumber(item:match("|cnIQ(%d)")) or nil
        if not q and item and C_Item then
            local id = tonumber(item:match("item:(%d+)"))
            q = id and Get(C_Item.GetItemQualityByID, id)
        end
        rollQ = q
        dropTarget.drops = dropTarget.drops or {}
        local e = { item = item, q = q, boss = run and Boss() or nil }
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
        dropTarget.drops[#dropTarget.drops + 1] = e
        -- in the bags before the roll was told: it was rolled for, after all
        for i = #(e.me and dropTarget.looted or {}), 1, -1 do
            local x = dropTarget.looted[i]
            if x.boss == e.boss and item and ItemID(x.item) == ItemID(item) then table.remove(dropTarget.looted, i) end
        end
        -- a raid night drops about 8 a boss: a run keeps them all, the open world its last 40
        while #dropTarget.drops > (dropTarget == run and 200 or 40) do table.remove(dropTarget.drops, 1) end
        if run and ns.Mugs and ns.Mugs.OnDrop then pcall(ns.Mugs.OnDrop, e, run) end
    end
    if not mine or type(mine.roll) ~= "number" then return end
    local kind = NEED[mine.state]
    local R = Rec()
    if not kind or not R then return end
    local item = Str(drop.itemHyperlink)
    local bucket = R.rolls[kind]
    local won = mine.isWinner and true or false
    Deeds.RollMonths(R.rolls)        -- (whatever an older version counted, before this one)
    bucket.n, bucket.sum, bucket.won = bucket.n + 1, bucket.sum + mine.roll, bucket.won + (won and 1 or 0)
    Deeds.RollMonths(R.rolls)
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
    -- and per dungeon or open-world session (overall + need/greed breakdown)
    local rollTarget = RunTarget()
    if rollTarget == world then EnsureWorld() end
    if rollTarget then
        local b = rollTarget.rolls or { n = 0, won = 0, sum = 0 }
        b.n, b.sum, b.won = (b.n or 0) + 1, (b.sum or 0) + mine.roll, (b.won or 0) + (won and 1 or 0)
        b[kind] = b[kind] or { n = 0, won = 0, sum = 0 }
        b[kind].n = (b[kind].n or 0) + 1
        b[kind].sum = (b[kind].sum or 0) + mine.roll
        b[kind].won = (b[kind].won or 0) + (won and 1 or 0)
        rollTarget.rolls = b
        if rollTarget == world and ns.UpdateHUD then pcall(ns.UpdateHUD) end
    end
    if won then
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
        if not rollQ and item then
            rollQ = tonumber(item:match("|cnIQ(%d)"))
            if not rollQ and id and C_Item then rollQ = Get(C_Item.GetItemQualityByID, id) end
        end
        Deed({ k = "roll", item = item, id = id, q = rollQ, roll = mine.roll, kind = kind, dg = run and run.id })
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
local resetAt      -- when you asked for a reset, until the game answers
if hooksecurefunc and ResetInstances then hooksecurefunc("ResetInstances", function() resetAt = GetTime() end) end

-- Optional AH market price via Auctionator (when installed), for tradeable items.
local function MarketPrice(link, id)
    local api = Auctionator and Auctionator.API and Auctionator.API.v1
    if not api then return nil end
    local ok, p
    if link and api.GetAuctionPriceByItemLink then
        ok, p = pcall(api.GetAuctionPriceByItemLink, ADDON, link)
        if ok and type(p) == "number" and p > 0 then return p end
    end
    if id and api.GetAuctionPriceByItemID then
        ok, p = pcall(api.GetAuctionPriceByItemID, ADDON, id)
        if ok and type(p) == "number" and p > 0 then return p end
    end
end

-- Look up an item's unit vendor price and optional Auctionator AH market price.
-- Returns vendor (copper), ah (copper or nil), boP (boolean).
function Deeds.ItemValue(link)
    local gii = GetItemInfoFn()
    if not link or type(gii) ~= "function" then return 0, nil, false end
    local ok, name, ilink, _, _, _, _, _, _, _, _, price, _, _, bindType = pcall(gii, link)
    if not ok or not name then return 0, nil, false end
    price = (not Secret(price)) and tonumber(price) or 0
    local id = type(link) == "number" and link or (type(ilink) == "string" and tonumber(ilink:match("item:(%d+)")))
    local boP = (not Secret(bindType)) and bindType == 1
    local mkt = not boP and MarketPrice(type(ilink) == "string" and ilink or (type(link) == "string" and link), id) or nil
    return price, mkt, boP
end

-- What an item you looted is worth: its vendor price (C_Item.GetItemInfo's
-- sellPrice, fallback global GetItemInfo), the same for everyone. An item the
-- client hasn't cached yet is asked again a few times. Also tracks optional AH
-- market value in r.market when Auctionator is installed.
local function Worth(link, n, r, tries)
    local gii = GetItemInfoFn()
    if type(gii) ~= "function" then return end
    local ok, name, ilink, _, _, _, _, _, _, _, _, price, _, _, bindType = pcall(gii, link)
    if not ok or not name then
        if (tries or 0) < 5 and C_Timer then
            C_Timer.After(1, function() if run == r or world == r then Worth(link, n, r, (tries or 0) + 1) end end)
        end
        return
    end
    price = (not Secret(price)) and tonumber(price) or 0
    if price > 0 then
        r.goods = (r.goods or 0) + price * n
        if ns.Farm then ns.Farm.Loot(price * n, r ~= world and r or nil) end
    end
    local id = type(link) == "number" and link or (type(ilink) == "string" and tonumber(ilink:match("item:(%d+)")))
    local boP = (not Secret(bindType)) and bindType == 1
    local mkt = not boP and MarketPrice(type(ilink) == "string" and ilink or (type(link) == "string" and link), id) or nil
    local unit = (mkt and mkt > price) and mkt or price
    if unit > 0 then r.market = (r.market or 0) + unit * n end
    if (r == world or r.out) and ns.UpdateHUD then pcall(ns.UpdateHUD) end
end

local function LootTarget()
    return RunTarget()
end

-- Worn gear taken off lands in the bags, and the bags and the slot don't change
-- in the same moment or in a fixed order. So whatever leaves a slot (left) is
-- set against what the bags gain of that item (got) once both have been quiet
-- for SWAP seconds; only the rest was looted.
local SWAP = 2
local worn                       -- slot -> item ID, bags' own slots (20-23) too
local swaps = {}                 -- item ID -> { left, got, link, target, turn }

local function Swap(id)
    local s = swaps[id] or { left = 0, got = 0, turn = 0 }
    swaps[id] = s
    s.turn = s.turn + 1
    local turn = s.turn
    C_Timer.After(SWAP, function()
        ScanWorn()               -- a slot read late starts the wait again
        if swaps[id] ~= s or s.turn ~= turn then return end
        swaps[id] = nil
        if s.got > s.left and (s.target == run or s.target == world) then
            Worth(s.link or id, s.got - s.left, s.target)
            Aside(Took, id, s.got - s.left, s.target)
            Aside(NameLooted)
        end
    end)
    return s
end

function ScanWorn()
    if type(GetInventoryItemID) ~= "function" then return end
    local now, less = {}, {}
    for slot = 1, 23 do
        local ok, id = pcall(GetInventoryItemID, "player", slot)
        if not ok or Secret(id) then id = worn and worn[slot] end   -- can't be read: as it was
        now[slot] = id
        if id then less[id] = (less[id] or 0) - 1 end
    end
    for _, id in pairs(worn or {}) do less[id] = (less[id] or 0) + 1 end
    local had = worn
    worn = now
    for id, n in pairs(less) do
        if had and n > 0 then
            local s = Swap(id)
            s.left = s.left + n
        end
    end
end

local function Worn(id)
    for _, w in pairs(worn or {}) do if w == id then return true end end
    return false
end

-- Disenchanting: the cast, then a loot window that came from an item. What lies
-- in it (made) isn't loot when it reaches the bags, which may be a moment after
-- the window has closed.
local DISENCHANT, MADE = 13262, 2
local castAt                     -- when a disenchant went off, until its window is found
local made, madeUntil = {}, 0    -- item ID -> how many

-- true: an item; false: a creature, a chest...; nil: the client doesn't say.
local OTHERS = { Creature = true, Vehicle = true, GameObject = true, Corpse = true, Pet = true }
local function FromItem(flag)
    local kind = (Str(Get(GetLootSourceInfo, 1)) or ""):match("^%a+")
    if kind == "Item" or (not Secret(flag) and flag == true) then return true end
    if OTHERS[kind or ""] then return false end
end

local function Disenchanted(flag, late)
    if not castAt or GetTime() - castAt > MADE then return end
    local item = FromItem(flag)
    if item == false or (late and not item) then return end
    local n = tonumber(Get(GetNumLootItems)) or 0
    if n == 0 then return end
    castAt = nil
    if GetTime() > madeUntil then made = {} end
    madeUntil = math.huge
    for i = 1, n do
        local link = Str(Get(GetLootSlotLink, i))
        local id = link and tonumber(link:match("item:(%d+)"))
        local ok, _, _, count = pcall(GetLootSlotInfo, i)
        if id then made[id] = (made[id] or 0) + (ok and not Secret(count) and tonumber(count) or 1) end
    end
end

-- How many of these were looted, once a disenchant's are taken off.
local function NotMade(id, n)
    if not made[id] or GetTime() > madeUntil then return n end
    local k = math.min(n, made[id])
    made[id] = made[id] - k
    return n - k
end

local function OnBagsChanged()
    if not HasContainerAPI() then return end
    ScanWorn()
    local now, links = ScanBags()
    if not now then return end
    local target = LootTarget()
    if not target or not bagSnap or NonLootOpen() then
        bagSnap, bagReady = now, true
        return
    end
    for id, cnt in pairs(now) do
        local prev = bagSnap[id] or 0
        local n = cnt > prev and NotMade(id, cnt - prev) or 0
        if n > 0 and (swaps[id] or Worn(id)) then
            local s = Swap(id)
            s.got, s.link, s.target = s.got + n, links[id], target
        elseif n > 0 then
            Worth(links[id] or id, n, target)
            Aside(Took, id, n, target)
        end
    end
    bagSnap, bagReady = now, true
    Aside(NameLooted)
end

local function OnLoot(text)
    if bagReady then return end -- combat-safe bag-delta tracking already values every looted item
    text = Str(text)
    local target = LootTarget()
    if not (text and target) or type(GetItemInfoFn()) ~= "function" then return end
    LOOT_ONE = LOOT_ONE or LinePattern(LOOT_ITEM_SELF)
    LOOT_MANY = LOOT_MANY or LinePattern(LOOT_ITEM_SELF_MULTIPLE)
    local link, n
    if LOOT_MANY then link, n = text:match(LOOT_MANY) end
    if not link and LOOT_ONE then link = text:match(LOOT_ONE) end
    link = link and link:match("|Hitem:[^|]+|h.-|h") and link
    if link then
        Worth(link, math.max(1, tonumber(n) or 1), target)
        Aside(Took, ItemID(link), math.max(1, tonumber(n) or 1), target)
        Aside(NameLooted)
    end
end

local function RecordCoin(delta, target)
    if not delta or delta <= 0 or not target then return end
    Add("gold", delta, target == run and run.z or nil)
    if ns.Farm then ns.Farm.Loot(delta, target == run and run or nil) end
    if target == run then
        run.gold = (run.gold or 0) + delta
    elseif target == world then
        EnsureWorld()
        world.coin = (world.coin or 0) + delta
        if ns.UpdateHUD then pcall(ns.UpdateHUD) end
    end
end

local function OnMoney()
    local now = Get(GetMoney)
    if not now then return end
    local was = money
    money = now
    if not was or now <= was then return end
    local delta = now - was
    local tnow = GetTime and GetTime() or 0
    if tnow <= questCoinUntil or NonLootOpen() then return end
    local target = RunTarget()
    -- Inside a dungeon or raid, every positive money delta while vendor/mail/
    -- bank/trade are closed is loot (catches party coin splits and combat-
    -- delayed CHAT_MSG_MONEY, just like FDJ, plus NonLootOpen guards).
    if target == run and not run.out then
        RecordCoin(delta, run)
        return
    end
    if looting or tnow <= moneyUntil then
        RecordCoin(delta, target)
    else
        pendingMoney, pendingMoneyAt = delta, tnow
    end
end

---------------------------------------------------------------- quests and levels

local function OnQuest(questID, xp, coin)
    if Secret(questID) then return end
    if type(coin) == "number" and not Secret(coin) and coin > 0 then
        questCoinUntil = (GetTime and GetTime() or 0) + 2
    end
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
    "PLAYER_ALIVE", "PLAYER_UNGHOST", "GROUP_ROSTER_UPDATE", "GROUP_LEFT",
    "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_MONEY", "PLAYER_MONEY", "LOOT_READY", "LOOT_OPENED", "LOOT_CLOSED",
    "PLAYER_LEVEL_UP", "PLAYER_EQUIPMENT_CHANGED", "LOOT_HISTORY_UPDATE_DROP", "QUEST_TURNED_IN",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CHAT_MSG_LOOT", "CHAT_MSG_SYSTEM",
    "BAG_UPDATE_DELAYED", "MERCHANT_SHOW", "MERCHANT_CLOSED", "MAIL_SHOW", "MAIL_CLOSED",
    "BANKFRAME_OPENED", "BANKFRAME_CLOSED", "TRADE_SHOW", "TRADE_CLOSED",
    "PLAYER_INTERACTION_MANAGER_FRAME_HIDE",
}
for _, e in ipairs(EVENTS) do pcall(frame.RegisterEvent, frame, e) end
if frame.RegisterUnitEvent then pcall(frame.RegisterUnitEvent, frame, "UNIT_SPELLCAST_SUCCEEDED", "player") end

local HANDLERS = {
    PLAYER_ENTERING_WORLD = function(login, reload)
        Unstick(true)
        if login or reload then
            if run then SetRun(run) else local R = Rec() if R then R.open = nil end end
            if ns.Farm then ns.Farm.Login() end
            OldRaids()
            FileHeld()
            -- (Life counts what was filed so far; the journal's old runs aren't
            -- growth, and Life takes them itself, with their dates)
            local Life = ns.Life
            if Life then pcall(Life.Scan) end
            TakeJournal()
            JournalTimes()
            if Life then pcall(Life.TakeJournal) end
            LostDoors()
        end
        -- a run left open by logging out inside ends where it was last seen,
        -- unless this is a /reload in the same dungeon
        if run and login and not reload then
            run.away = true
            -- logged out inside long ago: that run ended where it was last seen
            if not run.out and time() - (run.seen or run.t) > RESUME then run.out, run.vague = run.seen or run.t, true CloseRun() end
        end
        waking = login or reload or false
        Where()
        waking = false
        if run then run.away = nil end
        money = Get(GetMoney)
        Snapshot()
        ResetBagSnap()
    end,
    ZONE_CHANGED_NEW_AREA = Where,
    ENCOUNTER_START = function(id, name)
        if not run then return end
        Fought()
        run.down = nil
        name = Str(name)
        if name then
            if ns.DungeonLore and ns.DungeonLore.CanonicalBoss then
                name = ns.DungeonLore.CanonicalBoss(run.id, run.name, name)
            end
            NewCopy(name)
            if run.kind == "raid" then run.roster = Roster(run.roster or {}) end
            run.pull = run.pull or {}
            run.pull[name] = time()
            run.pulls = run.pulls or {}
            local pr = run.pulls[name] or { n = 0 }
            pr.n = (pr.n or 0) + 1
            run.pulls[name] = pr
            local there = {}
            for _, u in ipairs(InFight()) do there[Str(Get(UnitName, u)) or u] = true end
            run.activePull = { id = (not Secret(id)) and id or nil, name = name, start = time(), n = pr.n, there = there }
            if ns.HudInstance and ns.HudInstance.Refresh then ns.HudInstance.Refresh() end
        end
    end,
    ENCOUNTER_END = function(id, name, _, _, success)
        if not run or Secret(success) then return end
        name = Str(name)
        if not name then return end
        if ns.DungeonLore and ns.DungeonLore.CanonicalBoss then
            name = ns.DungeonLore.CanonicalBoss(run.id, run.name, name)
        end
        NewCopy(name)
        if run.kind == "raid" then run.roster = Roster(run.roster or {}) end
        local pulled = run.pull and run.pull[name]
        if run.pull then run.pull[name] = nil end
        local pullNum = run.activePull and run.activePull.n or (run.pulls and run.pulls[name] and run.pulls[name].n) or 1
        local was = run.activePull and run.activePull.there
        run.activePull = nil
        local dur = pulled and math.max(0, time() - pulled) or nil
        run.pullLog = run.pullLog or {}
        run.pullLog[#run.pullLog + 1] = { name = name, n = pullNum, dur = dur, kill = (success == 1) and true or false, t = time(),
            enc = (not Secret(id)) and id or nil }
        while #run.pullLog > PULLS_KEEP do table.remove(run.pullLog, 1) end
        -- a fight that ends without a kill: a wipe on that boss, or a reset
        if success ~= 1 then
            local r, p, units = run, run.pullLog[#run.pullLog], InFight(was)
            p.reset = true
            local function Judge()
                if r ~= run or not p.reset or not Wiped(units) then return end
                p.reset = nil
                if not r.down then CountWipe(name) end
            end
            Judge()
            -- (the last ones can fall a moment after the game calls it)
            if p.reset and C_Timer and C_Timer.After then
                C_Timer.After(2, function() Judge() RefreshInstanceHUDs() end)
            end
            RefreshInstanceHUDs()
            return
        end
        local list = run.bosses
        list[#list + 1] = { name = name, t = time(), enc = (not Secret(id)) and id or nil, dur = dur }
        local isBest = false
        if dur and dur > 0 then
            run.pulls = run.pulls or {}
            local pr = run.pulls[name] or { n = 1 }
            pr.cleared = true
            if not pr.best or dur < pr.best then pr.best = dur isBest = true end
            run.pulls[name] = pr
            -- (farming, it's against the other farms' kills)
            if run.farm and isBest then
                local R = Rec()
                local F = R and R.dg[run.id] and R.dg[run.id].farm
                isBest = F and F.bfast[name] and dur < F.bfast[name] or false
            end
        end
        if not run.out then run.go = run.go or pulled or time() end
        -- an end boss: the run is a clear, and over once you leave (a wing's
        -- end that leads on to another part stays open: DungeonLore.IsEnd).
        -- Raids without explicit lore don't close on the first boss kill, so
        -- releasing spirit after a wipe on boss #2 keeps the raid night open.
        local DL = ns.DungeonLore
        local isEnd, goesOn = (run.kind ~= "raid"), false
        if DL and (run.kind ~= "raid" or (DL.Adopt and DL.Adopt(run.id, run.name))) then
            isEnd, goesOn = DL.IsEnd(run.id, run.name, name)
        end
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
    PLAYER_REGEN_DISABLED = function()
        Fought()
        SawFight()
        if run and not IsDeadOrGhost() then run.down = nil end
    end,
    GROUP_ROSTER_UPDATE = function() OtherGroup() With() end,
    GROUP_LEFT = function()
        if run then run.regroup = true end
        if ns.Farm then ns.Farm.Gone() end
    end,
    PLAYER_REGEN_ENABLED = function()
        if run and run.go then Fought() elseif ns.Farm then ns.Farm.Touch() end
        Aside(NameLooted)
    end,
    CHAT_MSG_LOOT = function(text) OnLoot(text) end,
    CHAT_MSG_SYSTEM = function(text)
        -- "Scholomance has been reset.": a run you're out of is over
        local hidden = Secret(text)
        text = Str(text)
        RESET = RESET or LinePattern(INSTANCE_RESET_SUCCESS)
        -- (its text can be hidden from addons: alone and out of the door, a
        -- reset you just asked for can't fail)
        local mine = hidden and resetAt and GetTime() - resetAt <= 5 and run and run.out and not run.deadOut
            and not (IsInGroup and Get(IsInGroup) ~= false)
        if not mine and not (text and RESET and text:match(RESET)) then return end
        resetAt = nil
        if run and run.out then CloseRun() end
        if ns.Farm then ns.Farm.Gone() end
    end,
    PLAYER_DEAD = function()
        if run and not run.out then
            run.deaths = run.deaths + 1
            local b = run.activePull and run.activePull.name
            if b then run.bdeaths = AddTo(run.bdeaths, { [b] = 1 }) end
            run.deadOut = true
            for _, u in ipairs(InFight()) do
                fightWith = fightWith or {}
                fightWith[Str(Get(UnitName, u)) or u] = true
            end
            -- the others may fall after you, or after you've let go
            if CheckWipe() then RefreshInstanceHUDs() end
            if not watching and C_Timer and C_Timer.NewTicker then
                watching = C_Timer.NewTicker(1, function()
                    if CheckWipe() then RefreshInstanceHUDs() end
                    if not run or not IsDeadOrGhost() then watching:Cancel() watching = nil end
                end)
            end
        end
    end,
    PLAYER_ALIVE = function()
        if run and run.deadOut and not IsDeadOrGhost() then
            run.deadOut = nil
            RefreshInstanceHUDs()
        end
    end,
    PLAYER_UNGHOST = function()
        if run and run.deadOut and not IsDeadOrGhost() then
            run.deadOut = nil
            RefreshInstanceHUDs()
        end
    end,
    CHAT_MSG_COMBAT_XP_GAIN = OnXP,
    CHAT_MSG_MONEY = function()
        local tnow = GetTime and GetTime() or 0
        moneyUntil = tnow + 2
        if pendingMoney > 0 and tnow - pendingMoneyAt <= 2 then
            local delta = pendingMoney
            pendingMoney, pendingMoneyAt = 0, 0
            if tnow > questCoinUntil and not NonLootOpen() then
                RecordCoin(delta, RunTarget())
            end
        end
    end,
    PLAYER_MONEY = OnMoney,
    LOOT_READY = function()
        if NonLootOpen() and FromItem() == false then Unstick() end
        Disenchanted()
        Aside(LootWindow)
    end,
    LOOT_OPENED = function(_, fromItem)
        looting = true
        if NonLootOpen() and FromItem(fromItem) == false then Unstick() end
        Disenchanted(fromItem)
        Aside(LootWindow)
    end,
    LOOT_CLOSED = function()
        looting = false
        Aside(LootClosed)
        moneyUntil = GetTime() + 1
        if madeUntil == math.huge then madeUntil = GetTime() + MADE end
    end,
    UNIT_SPELLCAST_SUCCEEDED = function(unit, _, spell)
        if unit ~= "player" or Secret(spell) or spell ~= DISENCHANT then return end
        castAt = GetTime()
        if looting then Disenchanted(nil, true) end
    end,
    PLAYER_LEVEL_UP = OnLevel,
    PLAYER_EQUIPMENT_CHANGED = function(slot) ScanWorn() OnEquip(slot) end,
    LOOT_HISTORY_UPDATE_DROP = OnDrop,
    QUEST_TURNED_IN = OnQuest,
    BAG_UPDATE_DELAYED = OnBagsChanged,
    MERCHANT_SHOW = function() nonLootUI.merchant = true end,
    MERCHANT_CLOSED = function() nonLootUI.merchant = nil ResetBagSnap() end,
    MAIL_SHOW = function() nonLootUI.mail = true end,
    MAIL_CLOSED = function() nonLootUI.mail = nil ResetBagSnap() end,
    BANKFRAME_OPENED = function() nonLootUI.bank = true end,
    BANKFRAME_CLOSED = function() nonLootUI.bank = nil ResetBagSnap() end,
    TRADE_SHOW = function() nonLootUI.trade = true end,
    TRADE_CLOSED = function() nonLootUI.trade = nil ResetBagSnap() end,
    PLAYER_INTERACTION_MANAGER_FRAME_HIDE = function(kind)
        local k = not Secret(kind) and INTERACTION[kind]
        if k and nonLootUI[k] then nonLootUI[k] = nil ResetBagSnap() end
    end,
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
    pcall(OtherGroup)
    pcall(With)
    pcall(CheckWipe)
    Aside(NameLooted)
    if run and Over(run) then CloseRun() end
    if ns.Farm then pcall(ns.Farm.Now) end   -- (one left alone ends itself)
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

-- The raid night a visit belongs to (its row in the raid's log), if any. The
-- one you're in joins the night it would be filed under.
function Deeds.Night(id, t)
    local R = Rec()
    local X = R and R.raids and R.raids[id]
    for _, n in ipairs(X and X.log or {}) do
        if t >= n.t and t <= n.stop + (run and run.t == t and NIGHT or 0) then return n end
    end
end

-- Does the list still hold every deed of this campaign?
function Deeds.Whole(c)
    local since = DeedsSince()
    return not since or (c.start or 0) >= since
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

-- Active instance HUD context: "party" or "raid" when inside, OR when dead
-- and spirit-running back to a dungeon/raid run you died inside.
function Deeds.IsSpiritRun()
    if not run or not run.deadOut then return false end
    local inside = IsInsideAny()
    if inside then return false end
    return IsDeadOrGhost()
end

function Deeds.ActiveRunKind()
    local inside, kind = IsInsideAny()
    if inside then
        if kind == "party" or kind == "raid" then return kind end
        return nil
    end
    if run and run.deadOut and IsDeadOrGhost() then
        return InferKind(run)
    end
    return nil
end

-- The open run itself (Farm.lua).
function Deeds.Current() return run end

-- Read-only snapshot of the active dungeon or raid run (for HudInstance.lua).
-- A farm's run is held against the other farms' and nothing else.
function Deeds.Live()
    if not run then return nil end
    local R = Rec()
    local d = R and R.dg and R.dg[run.id] or nil
    local DL = ns.DungeonLore
    local lore = DL and DL.Adopt and DL.Adopt(run.id, run.name) or (DL and DL.BY and DL.BY[run.id]) or nil
    local aim = DL and DL.Aim and DL.Aim(run.id, run.name, run.bosses)
    -- the full clear it's on its way to: its fastest, the average of the same
    -- kind, and how long this one took once it is one
    local kind, full, cleared = aim, aim and d and not d.raid and Fulls(run.id, d)[aim], nil
    if kind and run.go and #(run.bosses or {}) > 0 and DL.Full(run.id, run.name, run.bosses) == kind then cleared = Clocked(run) end
    aim = aim and d and d.fast and d.fast[aim]
    local F
    if run.farm and ns.Farm then
        local farms = d and d.farm or {}
        F = ns.Farm.Records(farms.farms)
        F.bfast = farms.bfast or {}
        kind, full, cleared, aim = nil, nil, nil, nil
    end
    local coin, goods = run.gold or 0, run.goods or 0
    local market = (run.market and run.market > goods) and run.market or nil
    return {
        id = run.id,
        kind = InferKind(run),
        spiritRun = Deeds.IsSpiritRun(),
        name = run.name,
        diff = run.diff,
        t = run.t,
        go = run.go,
        fight = run.fight,
        -- (a farm's run counts from the door, not from its first fight: Clocked)
        elapsed = F and run.t and math.max(0, time() - run.t) or run.go and math.max(0, time() - run.go) or 0,
        doorElapsed = run.t and math.max(0, time() - run.t) or 0,
        best = aim and not aim.old and aim.len or nil,   -- the fastest full clear of the kind this run is
        bestOld = aim and aim.old or nil,
        aim = kind and DL.FullName(run.id, kind) or nil,   -- "full clear", a wing's name, "Emperor run"
        avgFull = full and full.n > 1 and math.floor(full.secs / full.n + 0.5) or nil,
        fullN = full and full.n or 0,
        cleared = cleared,
        kinds = d and d.fast and next(d.fast) ~= nil or false,
        farm = F,   -- { hour, rich, avg, n ... } its farms' records (Farm.Records), on a farm's run
        bfast = F and F.bfast or d and d.bfast or {},
        careerBosses = d and d.bosses or {},
        careerWipes = d and d.bwipes or {},
        mates = R and R.mates or {},
        bosses = run.bosses or {},
        bossList = lore and lore.bosses or nil,
        extraBosses = lore and lore.extra or nil,
        wings = lore and lore.wings or nil,
        wingNames = lore and lore.wingNames or nil,
        wipes = run.wipes or 0,
        wiped = run.wiped or {},
        deaths = run.deaths or 0,
        kills = run.kills or 0,
        gold = coin + goods,
        coin = coin,
        goods = goods,
        market = market,
        rolls = run.rolls,
        drops = run.drops or {},
        activePull = run.activePull,
        pulls = run.pulls or {},
        pullLog = run.pullLog or {},
    }
end

-- Read-only snapshot of open-world session loot & rolls (for War Table HUD).
function Deeds.WorldLive()
    EnsureWorld()
    local coin = world.coin or 0
    local goods = world.goods or 0
    local mkt = (world.market and world.market > goods) and world.market or nil
    return {
        world = true,
        coin = coin,
        goods = goods,
        gold = coin + goods,
        market = mkt,
        rolls = world.rolls,
        drops = world.drops,
    }
end

-- for tests
Deeds._CloseRun, Deeds._CheckGear = CloseRun, CheckGear
