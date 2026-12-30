-- Warpath: Mugs
-- 3.10: when the war table offers to raise a mug, and what travels with one.
-- Gesture.lua draws it (the offer, the flight, the arrival, the receipt);
-- this file decides when, to whom, and keeps the count. Brief: the stat
-- keeper's list (stat-keeper/mug-moments/MOMENTS.md, Dec 18; Joe approved
-- the gesture's round 3 at 22:52Z).
--
--  * Moments: things that happen with a companion (a party or raid member,
--    a guildmate or a Warpath ally who is with you: grouped, or within 40
--    yards). Each moment has a rank; moments that fire within PICK seconds
--    of each other compete and only the highest is offered (the rest are
--    dropped, not queued).
--  * The gate: never in combat; inside a dungeon or battleground only the
--    end of a battleground (a run is offered once you're out); at most one
--    offer per companion per 10 minutes, one of any kind per 3 minutes and
--    8 a session; Settings switches each group off; three "Not now"s in a
--    row on one moment mute it for the session.
--  * Firsts, rungs and levels of a companion only their own addon sees: it
--    sends one short note (M|n) to the group, the guild and allies online;
--    each Warpath companion who gets it is offered the mug, at any
--    distance; a plain level-up only with you (grouped or 40 yards).
--  * Raising sends M|r by whisper (an ally's inside AlliesSync's proven
--    envelope), so only Warpath users see the mug arrive; the emote is the
--    game's own (/toast, or /drink on Forever, which has no /toast), and
--    everyone nearby sees that.
--  * Kept (per character, db.mugs): per-pair counts (raised, received),
--    firsts and rungs already reached, levels already cheered per companion,
--    and the stat keeper's counts per moment: fired, offered, raised,
--    declined, timed out (Joe 22:15Z: "which moments actually fire").
--    The receipt per campaign is db.campaign.mugs (Gesture.lua).
--
--  * Next version (stat keeper's FINAL.md, Dec 19; Joe's picks 04:41-05:18Z):
--    many more moments of your own, funny ones too ("do:<key>" notes, M.DEEDS),
--    retuned ladders (value-based now: db.mugs.reach), notes made inside an
--    instance wait until you're out, biggest first, and db.mugs.log, the last 200 mugs given
--    and received with their reason (internal; the stat keeper reads it).
--
-- Reads only; nothing here changes another module's data. No
-- COMBAT_LOG_EVENT_UNFILTERED.
local ADDON, ns = ...
local C, S = ns.C, ns.S

local M = {}
ns.Mugs = M

M.PAIR_GAP = 600      -- one offer per companion per 10 minutes
M.GAP = 180           -- one offer of any kind per 3 minutes
M.SESSION = 8         -- offers per play session
M.NO_MUTE = 3         -- "Not now"s in a row that mute a moment for the session
M.NEAR = 40           -- yards: a guildmate or ally this close is "with you"
M.PICK = 0.4          -- seconds in which moments compete
M.IN_MANUAL_CD = 30   -- per-sender incoming cooldown for manual toasts (seconds)
M.IN_MOMENT_CD = 10   -- per-sender+kind+detail incoming cooldown for moment mugs (seconds)
M.MANUAL_SEND_CD = 15 -- per-target outgoing cooldown for manual quick-raises (seconds)
M.ARRIVE_CAP = 10     -- bounded combat arrival queue
M.ARRIVE_TTL = 600    -- 10 minute expiry for queued combat arrivals
M.COMBAT_BREATHER = 1.5 -- wait after combat ends before flushing queued mugs
M.LATELY = 600        -- a mug still lands from someone you were grouped with this recently
M.JOIN_WAIT = 70      -- seconds in your group for someone's Warpath to answer the ping
M.REUNION = 14 * 86400
M.TONIGHT = 3 * 3600  -- grouped time with one companion this session
M.FOUGHT = 3          -- honourable kills within FOUGHT_SECS while grouped
M.FOUGHT_SECS = 300
M.AVENGE_SECS = 900   -- they kill your killer within 15 min, anywhere
M.PAIRS = 200         -- companions kept in db.mugs.pairs
M.SCAN = 5
M.RECORD_AFTER = 10   -- closed campaigns before a record counts
M.RECORD_BY = 1.1     -- and it must beat the old one by 10%

-- Settings (Settings > Alerts > "Raising a mug"). Here, not in Warpath.lua,
-- so the feature carries its own defaults; Events.lua fills missing keys
-- from C.CFG_DEFAULTS at login.
for k, v in pairs({ mugOn = true, mugRuns = true, mugLevels = true, mugFirsts = true, mugFriends = true, mugFell = false }) do
    C.CFG_DEFAULTS[k] = v
end

local db, cfg
local function Secret(v) return ns.Secret and ns.Secret(v) end
local function Str(v) return type(v) == "string" and v ~= "" and not Secret(v) and v or nil end
local function Num(v) return type(v) == "number" and not Secret(v) and v or nil end
local function Get(fn, ...)
    if type(fn) ~= "function" then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok or Secret(a) then return nil end
    return a, b, c
end
-- itemID, type, subType, equipLoc, icon, classID, subClassID. Forever has
-- C_Item.GetItemInfoInstant but no global GetItemInfoInstant (probe 07:14Z Dec 19).
local function ItemInstant(item)
    local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if type(fn) ~= "function" or item == nil then return nil end
    local ok, id, kind, sub, loc, icon, classID, subID = pcall(fn, item)
    if not ok then return nil end
    return id, kind, sub, loc, icon, Num(classID), Num(subID)
end

---------------------------------------------------------------------------
-- Names. On Forever UnitName gives the first name, senders and the roster
-- "First Last" (some stores "First-Last"): match on the full normalized name
-- (like Share.lua / Allies.lua / Log.lua) so players sharing a first word
-- ("The ...", "Mr ...", "Traic ...") never collide. Bare first names from
-- legacy sources are upgraded via ResolveName only when unambiguous.
---------------------------------------------------------------------------
local function Show(name) return ns.DisplayName and ns.DisplayName(name) or name end
local NAME_PREFIX = {
    the = true, sir = true, mr = true, mrs = true, ms = true, dr = true,
    st = true, lil = true, big = true, old = true, young = true,
    lady = true, lord = true, king = true, queen = true, captain = true, cap = true,
}
function M.FirstName(name)
    name = Str(name)
    if not name then return name end
    local d = Show(name) or name
    local first = d:match("^%s*([^%s%-]+)") or d
    if NAME_PREFIX[first:lower()] and d:find("[%s%-]") then
        return d
    end
    return first
end
local function FirstKey(name)
    name = Str(name)
    if not name then return "" end
    return (name:match("^%s*([^%s%-]+)") or name):lower()
end
local function Key(name)
    name = Str(name)
    if not name then return "" end
    local d = Show(name) or name
    return (d:gsub("[%s%-]", ""):lower())
end
M.Key = Key
M.FirstKey = FirstKey
local function IsMe(name)
    if not Str(name) then return false end
    if ns.IsMe and ns.IsMe(name) then return true end
    local me = ns.myFull or ns.myName or Get(UnitName, "player")
    return me ~= nil and Key(name) == Key(me)
end

-- { unit, name, short, class, key } for everyone in your group. Read once per
-- tick or event (Held): every name lookup asks for it, which in a raid was
-- 13,000 name reads a second.
local holding, units1 = 0, nil
local function Held(fn, ...)
    holding = holding + 1
    local ok, err = pcall(fn, ...)
    holding = holding - 1
    if holding == 0 then units1 = nil end
    return ok, err
end
local function Units()
    if units1 then return units1 end
    local list = {}
    if not Get(IsInGroup) then return list end
    local units = {}
    if Get(IsInRaid) then
        for i = 1, math.min(40, Num(Get(GetNumGroupMembers)) or 40) do units[#units + 1] = "raid" .. i end
    else
        for i = 1, 4 do units[#units + 1] = "party" .. i end
    end
    for _, u in ipairs(units) do
        local short = Str(Get(UnitName, u))
        if short and short ~= UNKNOWNOBJECT then
            local full = ns.FullName and ns.FullName(u)
            local disp = Show(full or short)
            if disp and not IsMe(disp) and not (Get(UnitIsUnit, u, "player")) then
                local _, class = Get(UnitClass, u)
                list[#list + 1] = { unit = u, name = disp, short = short, class = Str(class), key = Key(disp) }
            end
        end
    end
    if holding > 0 then units1 = list end
    return list
end
M.Units = Units

-- Upgrade a bare first name (or "First-Forever") to a full "First Last" when
-- there is an unambiguous single match in party/raid, guild roster, or allies.
-- Never guesses when multiple candidates share the first word.
local function ResolveName(name)
    name = Str(name)
    if not name then return nil, nil end
    local d = Show(name) or name
    local k = Key(d)
    local hasSpace = d:find(" ", 1, true) ~= nil
    if hasSpace then
        for _, p in ipairs(Units()) do
            if p.key == k then return p.name, p.class end
        end
        if ns.Roster and ns.Roster.Find then
            local r = ns.Roster.Find(d)
            if r then return Show(r), nil end
        end
        if ns.Allies and ns.Allies.Find then
            local p = ns.Allies.Find(d)
            if p and p.st == "ok" and type(p.chars) == "table" then
                local c = p.chars[ns.Roster and ns.Roster.Key and ns.Roster.Key(d) or k]
                if c and Str(c.n) then return Show(c.n), c.k end
            end
        end
        -- Handle "First-Forever" or "First-<Realm>" in emotes/events when no
        -- exact two-word match exists in group/roster/allies.
        local realm = Str(Get(GetNormalizedRealmName))
        local tail = d:match("%s+(%S+)$")
        if tail and (tail == "Forever" or (realm and tail:lower() == realm:lower())) then
            local fk = FirstKey(d)
            local hit, n = nil, 0
            for _, p in ipairs(Units()) do
                if FirstKey(p.name) == fk then hit, n = p, n + 1 end
            end
            if n == 1 then return hit.name, hit.class end
        end
        return d, nil
    end
    local fk = FirstKey(d)
    if fk == "" then return d, nil end
    -- 1. Party / raid
    local hit, n = nil, 0
    for _, p in ipairs(Units()) do
        if FirstKey(p.name) == fk then hit, n = p, n + 1 end
    end
    if n == 1 then return hit.name, hit.class end
    if n > 1 then return d, nil end
    -- 2. Guild roster (online first, else full roster)
    if ns.Roster and ns.Roster.loaded and type(ns.Roster.names) == "table" then
        local onHit, onN, allHit, allN = nil, 0, nil, 0
        for rk, full in pairs(ns.Roster.names) do
            if FirstKey(full) == fk then
                allHit, allN = full, allN + 1
                if ns.Roster.online and ns.Roster.online[rk] then onHit, onN = full, onN + 1 end
            end
        end
        if onN == 1 then return Show(onHit), nil end
        if onN == 0 and allN == 1 then return Show(allHit), nil end
        if allN > 1 then return d, nil end
    end
    -- 3. Accepted allies (online first, else all)
    if ns.Allies and ns.Allies.List then
        local onHit, onN, allHit, allN = nil, 0, nil, 0
        for _, p in ipairs(ns.Allies.List()) do
            if p.st == "ok" and p.key and type(p.chars) == "table" then
                for _, c in pairs(p.chars) do
                    if Str(c.n) and FirstKey(c.n) == fk then
                        allHit, allN = c, allN + 1
                        if ns.Allies.Online and ns.Allies.Online(c.n) then onHit, onN = c, onN + 1 end
                    end
                end
            end
        end
        if onN == 1 then return Show(onHit.n), onHit.k end
        if onN == 0 and allN == 1 then return Show(allHit.n), allHit.k end
    end
    return d, nil
end
M.ResolveName = ResolveName

local function InGroup(name)
    name = Str(name)
    if not name then return nil end
    local r = ResolveName(name) or Show(name)
    local k = Key(r)
    for _, p in ipairs(Units()) do if p.key == k then return p end end
end

local function Ally(name)
    local A = ns.Allies
    if not (A and A.Find and Str(name)) then return nil end
    local r = ResolveName(name) or Show(name)
    local p = A.Find(r)
    if p and p.st == "ok" and p.key then return p end
end

local function Guildmate(name)
    if not (ns.Roster and ns.Roster.Known and Str(name)) then return false end
    local r = ResolveName(name) or Show(name)
    return ns.Roster.Known(r) == true
end

-- A companion: grouped with you, a guildmate, or a Warpath ally. Nearness
-- for the last two comes with their note (Near below).
local function Companion(name)
    if not Str(name) or IsMe(name) then return false end
    local r = ResolveName(name) or Show(name)
    if IsMe(r) then return false end
    return InGroup(r) ~= nil or Guildmate(r) or Ally(r) ~= nil
end
M.Companion = Companion

local function GroupChannel()
    if LE_PARTY_CATEGORY_INSTANCE and Get(IsInGroup, LE_PARTY_CATEGORY_INSTANCE) then return "INSTANCE_CHAT" end
    if Get(IsInRaid) then return "RAID" end
    if Get(IsInGroup) then return "PARTY" end
    return nil
end

local function Pos()
    local map = Num(Get(C_Map and C_Map.GetBestMapForUnit, "player"))
    if not map then return nil end
    local p = Get(C_Map.GetPlayerMapPosition, map, "player")
    if not p then return map end
    local x, y = Get(p.GetXY, p)
    return map, Num(x), Num(y)
end

local function Near(map, x, y)
    local m2, x2, y2 = Pos()
    if not (map and m2 and x and y and x2 and y2) then return false end
    local ax, ay, bx, by
    if ns.WorldXY then
        ax, ay = ns.WorldXY(map, x, y)
        bx, by = ns.WorldXY(m2, x2, y2)
    end
    if ax and ay and bx and by then return (ax - bx) ^ 2 + (ay - by) ^ 2 <= M.NEAR * M.NEAR end
    return map == m2 and (x - x2) ^ 2 + (y - y2) ^ 2 <= 0.004 ^ 2
end
M.Near = Near

---------------------------------------------------------------------------
-- Words. Each moment: the offer's line (about them; %s is their name) and
-- the arrival's grey line on their screen ("for ..."). Plain words first
-- (Joe's clarity rule); detail is one short field, d2 a second.
---------------------------------------------------------------------------
local function Comma(n)
    local s = tostring(math.floor(n))
    local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
    return (out:gsub("^,", ""))
end
local function Nth(n)
    local t = n % 100
    local suf = (t >= 11 and t <= 13) and "th" or ({ "st", "nd", "rd" })[n % 10] or "th"
    return Comma(n) .. suf
end
M.Nth = Nth

-- Level milestones and class moments (Joe 22:11Z; the levels checked
-- against the Forever ability pages on warcraft.wiki.gg, Dec 18: every one
-- matches Classic, Ghost Wolf at 20 and riding at 40).
M.LEVELS = {
    [10] = "%s reached 10: talents open up",
    [40] = "%s reached 40: go get a mount!",
    [60] = "%s reached 60, the top!",
}
M.LEVEL_EVERY = 5   -- a plain level offers a mug at 15, 25 and so on (3.10.6: every one was about 50 a friend)
M.LEVEL_TIER = { [40] = 2, [60] = 3 }   -- Joe, Dec 21: 60 is a big deal (the rest are 1 mug)
M.CLASS = {
    DRUID = { [10] = "Bear form! Go get it, %s", [16] = "%s can swim as a seal now", [20] = "Cat form, %s",
        [30] = "Travel form: get moving, %s" },
    SHAMAN = { [20] = "Ghost Wolf: get moving, %s", [30] = "%s can come back from the dead now" },
    HUNTER = { [10] = "Go tame a pet, %s" },
    WARLOCK = { [10] = "New demon for %s", [20] = "New demon for %s", [30] = "New demon for %s",
        [40] = "Free horse! %s's demon steed" },
    PALADIN = { [40] = "%s's warhorse is ready" },
    MAGE = { [20] = "%s can teleport home now", [40] = "%s can open portals now" },
    WARRIOR = { [10] = "%s learns Defensive Stance", [30] = "%s learns Berserker Stance" },
    ROGUE = { [20] = "%s can make poisons now" },
    PRIEST = { [10] = "%s can bring people back now" },
}

-- Firsts (their own addon spots them and sends a note)
M.FIRSTS = {
    flight = { "%s's first flight", "for your first flight" },
    ah     = { "%s sold something at the auction house!", "for your first sale" },
    city   = { "%s's first time in %2", "for your first time in %2" },
    ride   = { "%s's first ride", "for your first ride" },
    gold   = { "%s has 100 gold: mount money!", "for your first 100 gold" },
    dg     = { "%s's first dungeon", "for your first dungeon" },
    bgwin  = { "%s's first battleground win", "for your first battleground win" },
    hk     = { "%s's first player kill", "for your first player kill" },   -- Warpath's own count (db.kills)
    grudge = { "%s settled a first grudge", "for your first grudge settled" },
    epic   = { "%s's first epic!", "for your first epic", t = 2 },
    skill  = { "%s hit %3 in %2", "for %3 in %2" },
    exalted = { "%s is Exalted with %2", "for Exalted with %2", t = 2 },
}

-- Ladders (Joe 22:14Z: rungs on a ladder): 1 mug, 2 mugs, a keg.
-- Next version: more steps on some (tiers say which step is 1 mug, 2 or a
-- keg), and words said to the one being cheered ("You've ...").
M.LADDERS = {
    mobs    = { 10000, 50000, 250000, "%s's %n kill!", "for your %n kill", own = true },   -- Joe: 1,000 came too fast
    -- Warpath's own kill count (db.kills: enemy players it saw you kill, outside
    -- instances). 3.10.1 (Joe 05:55Z Dec 19): 100, 500, 1,000, said as player
    -- kills. Its reach is kept under a new name ("kills2"), so the retune
    -- starts quietly for anyone already past a step (a beta that kept "hk"
    -- at 100 would otherwise tell an old 500).
    hk      = { 100, 500, 1000, "%s's %n player kill!", "You've killed %c enemy players", own = true, reach = "kills2" },
    runs    = { 25, 100, 500, "%s's %n dungeon run!", "for your %n dungeon run", own = true },
    bgwins  = { 10, 100, 500, "%s's %n battleground win!", "for your %n battleground win", own = true },
    grudges = { 10, 50, 200, "%s has settled %c grudges", "for settling %c grudges", own = true },
    gold    = { 500, 5000, 25000, "%s has earned %c gold", "for earning %c gold", own = true },   -- 100 repeated the first 100 gold
    quests  = { 50, 100, 250, 500, 1000, 1250, 1500, "%s has done %c quests", "You've done %c quests",
        tiers = { 1, 1, 1, 1, 2, 2, 3 }, own = true, rare = false },
    flights = { 100, 500, 1000, "%s's %n flight", "Your %n flight", own = true },
    camps   = { 50, 250, 1000, "%s's %n campaign", "Your %n campaign", own = true },
    met     = { 500, 2000, "%s has met %c players", "You've met %c players", own = true },
    hearth  = { 100, 500, 1000, "%s has gone home %c times", "You've gone home %c times", own = true },
    mugsup  = { 100, 500, 1000, "%s raised %c mugs. Pace!", "%c mugs raised. Pace yourself.", own = true },
    sales   = { 250, 1000, 5000, "%s's %n auction sale", "%n sale. A true merchant.", own = true },
    gmiles  = { 50, 100, 250, "%s has walked %c miles dead", "%c miles walked as a ghost", tiers = { 2, 2, 3 }, own = true },
    pruns   = { 10, 50, 100, "Your %n run with %s", "for %c runs together" },
    phours  = { 10, 100, 500, "%c hours on the road with %s", "for %c hours together" },
}

-- Dropped in 3.10.6: an older Warpath still tells them (not offered) and still
-- raises mugs for them (shown with their words). Three blues: Joe, Dec 28,
-- "a lot of blues are not fantastic": the colour says nothing about the item.
M.GONE = { ["do:twice"] = true, ["do:blues3"] = true }

-- rank: lower wins. group: the Settings switch. Order (MOMENTS.md): a
-- resurrect, then a keg, then the run and the battleground, then class and
-- level milestones with two-mug rungs, then firsts with one-mug rungs, then
-- a plain level, then the rest in the stat keeper's order.
local T = {}
local function Def(kind, rank, group, offer, why, extra)
    local e = extra or {}
    e.rank, e.group, e.offer, e.why = rank, group, offer, why
    T[kind] = e
end
Def("rez", 1, "mugFriends", "%s brought you back", "for bringing them back")
Def("run", 3, "mugRuns", "Good run with %s", "for the run in %2")
Def("bg", 4, "mugRuns", "Won %2 with %s", "for the win in %2", { inside = true })
Def("class", 5, "mugLevels", nil, "for reaching %2", { inside = true })
Def("mile", 5.5, "mugLevels", nil, "for reaching %2", { inside = true })
Def("first", 6, "mugFirsts", nil, nil, { inside = true })
Def("lvl", 7, "mugLevels", "%s reached %2!", "for reaching %2", { inside = true })
Def("ally", 8, "mugFriends", "%s is now your ally", "for becoming allies")
Def("grudge", 9, "mugRuns", "%s helped settle your grudge with %2", "for settling a grudge with %2")
Def("reunion", 10, "mugFriends", "%s, first time in %2", "for meeting again")
Def("anniv", 11, "mugFriends", "%2 since you met %s", "for %3 since you met")
Def("duel", 12, "mugRuns", "Good duel, %s", "for the duel")
Def("loot", 13, "mugRuns", "%s won %2", "for winning %2")
Def("record", 14, "mugRuns", "%2 yet, with %s", "for the %3")
Def("tonight", 15, "mugFriends", "Three hours out with %s tonight", "for three hours out tonight")
Def("inn", 16, "mugFriends", "Back at the inn with %s", "for a drink at the inn")
Def("guild", 17, "mugFriends", "Welcome to the guild, %s", "for joining the guild")
Def("fought", 18, "mugRuns", "Fought beside %s", "for fighting side by side")
Def("join", 19, "mugFriends", "%s joins you", "for joining up")
Def("avenged", 20, "mugRuns", "%s avenged you", "for avenging them")
Def("fell", 21, "mugFell", "Fell together, rose together, %s", "for getting back up together")
Def("toast", 22, "mugOn", nil, "for a toast")   -- you typed /toast at them
M.MOMENTS = T
Def("mugs50", 14.5, "mugFriends", "50 mugs with %s!", "for 50 mugs together")
Def("deed", 6, "mugFirsts")   -- every "do:<key>" below (the gate and the switch)

-- Out-of-combat run-relevant deeds allowed to offer inside dungeons and raids
M.INSIDE_DEEDS = {
    roll99 = true, roll1 = true, lowwin = true, greed100 = true, need100 = true,
    lost10 = true, blue1 = true, wipes3 = true,
    dgclear = true, fast = true, raidclear = true,
}

-- What waits (3.10.5, Joe Dec 21: "shouldn't it just queue on the raise a mug
-- list?"). A moment you can't be offered now (a fight, a card just gone, a
-- dungeon) waits and comes with the next card, unless it's in NOW: small, or
-- funny only while it's happening. Two mugs or a keg is big: it waits longer,
-- and its sender keeps it until someone with Warpath is there to hear it.
-- A run or a battleground won is a round for the whole group: it waits out a
-- fight or the last card, so nobody is left off it.
M.WAIT, M.WAIT_BIG, M.WAIT_FIGHT, M.WAIT_ROUND = 1800, 7200, 600, 300
M.NOW = { lvl = true, duel = true, loot = true, inn = true, join = true, rez = true, fell = true,
    ["do:dgclear"] = true, ["do:bgfirst"] = true, ["do:late"] = true, ["do:long8"] = true, ["do:afk"] = true,
    ["do:queue"] = true, ["do:rags"] = true, ["do:broke"] = true }
M.NOW_FIRSTS = { flight = true, ah = true, city = true, ride = true, dg = true, bgwin = true }
M.FIGHT = { grudge = true, avenged = true, record = true, fought = true }   -- until the fight's over
function M.WaitFor(kind, tier, detail)
    if (tier or 1) >= 2 then return M.WAIT_BIG end
    if M.NOW[kind] or (kind == "first" and M.NOW_FIRSTS[tostring(detail or ""):match("^[^~]*")]) then return nil end
    if kind == "run" or kind == "bg" then return M.WAIT_ROUND end
    return M.FIGHT[kind] and M.WAIT_FIGHT or M.WAIT
end

-- Next version: your own moments, told to companions as "do:<key>" with the
-- detail "subject~number" (%2 the subject, %3 the number). o: the offer on
-- their screen (%s your first name); w: the line on yours when the mug
-- lands, said to you, at most ~50 letters (AD 05:23Z: two lines at headline
-- size, never shrunk). t: the tier (1 mug, 2 mugs, 3 a keg), or a function
-- of the number and subject. rare: Rare (true) or Uncommon (false), for the
-- sender cap. An older Warpath doesn't know "do:" and ignores the note.
local function ByN(marks) return function(n) return marks[n] or 1 end end
M.DEEDS = {
    -- milestones
    dgclear  = { t = 1, rare = false, o = "%s cleared %2!", w = "Your first clear of %2" },
    alldg    = { t = 3, rare = true, o = "%s cleared every dungeon!", w = "You've cleared every dungeon" },
    bgfirst  = { t = 1, rare = true, o = "%s's first %2 win", w = "Your first win in %2" },
    allbg    = { t = 2, rare = true, o = "%s won every battleground!", w = "You've won every battleground" },
    bgrow    = { t = ByN({ [5] = 1, [10] = 2, [20] = 3 }), rare = false, o = "%s won %3 in a row!", w = "%3 battleground wins in a row" },
    nemesis  = { t = 2, rare = false, o = "%s killed their nemesis!", w = "You killed your nemesis, %2" },
    fast     = { t = 1, rare = false, o = "%s's fastest %2", w = "Your fastest %2 yet" },
    need100  = { t = 1, rare = false, o = "%s rolled a 100 on Need", w = "You rolled a 100 on Need" },
    record   = { t = 1, rare = false, o = "%s beat a record: %2", w = "New record: %2" },
    revered  = { t = 1, rare = false, o = "%s is Revered with %2", w = "Revered with %2" },
    cont     = { t = 2, rare = true, o = "%s has seen all of %2", w = "Every zone in %2" },
    world    = { t = 3, rare = true, o = "%s has seen every zone!", w = "Every zone there is" },
    day      = { t = function(n) return (n == 30 or n == 50 or n == 100) and 3 or n % 10 == 0 and 2 or 1 end, rare = false,
        o = "%s has played %2", w = "You've played %2" },
    fullset  = { t = function(_, sub) return sub == "epic" and 3 or sub == "blue" and 2 or 1 end, rare = true,
        o = "%s wears a full %2 set", w = "A full %2 set" },
    fastmount = { t = 3, rare = true, o = "%s got a fast mount!", w = "You got a fast mount" },
    raid     = { t = 2, rare = true, o = "%s's first raid!", w = "Your first raid" },   -- heard from 3.10.4 and older; not told since 3.10.5
    raidclear = { t = 3, rare = true, o = "%s cleared %2!", w = "Your first clear of %2" },   -- each raid's first full clear
    legend   = { t = 3, rare = true, o = "%s got a legendary!", w = "You got a legendary" },
    wepic    = { t = 2, rare = true, o = "%s found an epic outdoors", w = "An epic, out in the world" },
    gold1k   = { t = 2, rare = true, o = "%s has 1,000 gold on hand", w = "You have 1,000 gold on hand" },
    cff      = { t = 2, rare = true, o = "%s maxed all three hobbies", w = "Cooking, First Aid, Fishing: maxed" },
    enemycap = { t = 1, rare = true, o = "%s walked into %2!", w = "You walked into %2" },
    duels    = { t = 2, rare = true, o = "%s won 10 duels in a row", w = "You won 10 duels in a row" },
    oldgrudge = { t = 2, rare = true, o = "%s settled an old grudge", w = "Old grudge settled: %2" },
    year     = { t = 3, rare = true, o = "A year of Warpath for %s!", w = "A year since Warpath first saw you" },
    blue1    = { t = 1, rare = false, o = "%s won their first blue!", w = "Your first blue" },
    allies10 = { t = 1, rare = true, o = "%s has 10 Warpath allies", w = "You have 10 Warpath allies" },
    people50 = { t = 1, rare = true, o = "%s has shared 50 mugs around", w = "Mugs shared with 50 people" },
    -- the funny ones (Joe 04:44Z: "I really like the funny ones. More.")
    roll99   = { t = 1, rare = false, o = "%s rolled 99 and still lost", w = "You rolled 99 and still lost" },
    roll1    = { t = 1, rare = false, o = "%s rolled a 1. Ouch.", w = "You rolled a 1. Ouch." },
    lowwin   = { t = 1, rare = false, o = "%s won Need with a %3. How?", w = "Won Need with a %3. How?" },
    greed100 = { t = 1, rare = false, o = "%s wasted a 100 on Greed", w = "You wasted a 100 on Greed" },
    twice    = { t = 1, rare = true, o = "Same roll twice, %s!", w = "Same number twice in a row" },   -- M.GONE
    lost10   = { t = 1, rare = false, o = "%s lost %3 rolls in a row", w = "%3 lost rolls. The dice hate you.", d3 = "10" },   -- d3: up to 3.10.5 it was always 10, and said no number
    dry      = { t = 1, rare = false, o = "10 runs, no blue for %s", w = "10 dungeons and not one blue" },
    blues3   = { t = 1, rare = false, o = "Three blues for %s. Share?", w = "Three blues in one run. Share?" },   -- M.GONE
    air      = { t = 2, rare = true, o = "%s: %2 on flight paths", w = "%2 on flight paths" },
    town     = { t = 2, rare = true, o = "%s: a whole day in town", w = "A whole day standing around in town" },
    afk      = { t = 1, rare = false, o = "2 hours AFK today, %s", w = "2 hours AFK today" },
    hhome    = { t = 1, rare = true, o = "%s hearthed home from home", w = "Hearthed home from home. 10 times." },
    spend    = { t = 2, rare = true, o = "%s spent 500 gold at once", w = "500 gold in one go. Worth it?" },
    broke    = { t = 1, rare = true, o = "%s is down to the last silver", w = "Last silver. Need a coin?" },
    queue    = { t = 1, rare = false, o = "%s queued %3 min. Drink up.", w = "%3 min in the queue. Have a drink." },
    bglost8  = { t = 1, rare = false, o = "8 losses in a row for %s", w = "8 losses in a row. On the house." },
    late     = { t = 1, rare = false, o = "Still up at 3 AM, %s?", w = "Still up at 3 AM?" },
    long8    = { t = 1, rare = false, o = "8 hours straight, %s. Water?", w = "8 hours straight. Water break?" },
    ghost    = { t = 2, rare = true, o = "5 hours as a ghost, %s", w = "5 hours as a ghost" },
    corpse   = { t = 1, rare = false, o = "%s's longest corpse run: %3 min", w = "Longest corpse run yet: %3 min" },
    wipes3   = { t = 1, rare = false, o = "%s wiped %3 times, then won", w = "Wiped %3 times and still finished" },
    outbid   = { t = 1, rare = false, o = "%s, outbid 5 times today", w = "Outbid 5 times on one thing today" },
    back     = { t = 1, rare = true, o = "%s is back after %3 days!", w = "Back after %3 days. Welcome!" },
    pole     = { t = 1, rare = true, o = "%s ran a dungeon holding a rod", w = "A whole dungeon with a fishing pole" },
    unarmed  = { t = 2, rare = true, o = "%s hit 300 Unarmed!", w = "300 Unarmed. Who needs a weapon?" },
    rags     = { t = 1, rare = true, o = "Fighting in rags, %s?", w = "Fighting in rags? Time to repair." },
    respec   = { t = 1, rare = true, o = "%s reset talents 5 times", w = "5 talent resets. Still deciding?" },
    slow     = { t = 1, rare = true, o = "Not 60 after 15 days, %s?", w = "15 days played. Enjoying the view?" },
    explvl   = { t = 1, rare = true, o = "%s levelled up exploring", w = "Levelled up just by exploring" },
    -- 3.10.1: once per account, for updating (M.WelcomeTick below)
    welcome  = { t = 1, rare = true, o = "%s got the mug update!", w = "Welcome to the mug update!" },
    -- a brand-new install, from 3.10.1 on (Joe 06:50Z: it lives on)
    joined   = { t = 1, rare = true, o = "%s joined Warpath!", w = "Welcome to Warpath!" },
    -- 3.10.2 (Joe 22:55Z Dec 19: "5+ kill streaks and the milestones after
    -- should have one"): the book's streak names (Phrases.STREAKS, the
    -- Tally's Streaks grid). Rampage 5 = 1 mug, Warmonger 10 and
    -- Unstoppable 15 = 2, Legend of the Warpath 20 and every 10 after = keg.
    streak   = { t = function(n) return n >= 20 and 3 or n >= 10 and 2 or 1 end, rare = false,
        o = "%s: %2!", w = "%3 kills in a row, no deaths" },
}

local function Fill(fmt, name, d2, d3)
    if not fmt then return nil end
    local map = { ["2"] = d2 or "", ["3"] = d3 or "" }
    if name then map.s = name end
    return (fmt:gsub("%%([s23])", map))
end

local function Split(detail)
    local a, b = tostring(detail or ""):match("^([^~]*)~?(.*)$")
    return a ~= "" and a or nil, b ~= "" and b or nil
end

-- The rung's words: %n the ordinal, %c the plain count
local function RungWords(fmt, n)
    return (fmt:gsub("%%([nc])", { n = Nth(n), c = Comma(n) }))
end

-- a ladder's steps: its leading numbers (the offer and why follow them)
local function Steps(L)
    local n = 0
    while type(L[n + 1]) == "number" do n = n + 1 end
    return n
end
M.Steps = Steps

-- kind, detail -> the tier (1-3) and the two lines. side: "offer" (name
-- given) or "why".
function M.Words(kind, detail, name, class)
    local d2, d3 = Split(detail)
    local ladder = kind:match("^rung:(%w+)$")
    if ladder then
        local L = M.LADDERS[ladder]
        local n = tonumber(d2) or 0
        local tier = 1
        if not L then return tier, nil, nil end
        local k = Steps(L)
        for i = 1, k do if n >= L[i] then tier = L.tiers and L.tiers[i] or i end end
        return tier, Fill(RungWords(L[k + 1], n), name), RungWords(L[k + 2], n)
    end
    local deed = kind:match("^do:(%w+)$")
    if deed then
        local e = M.DEEDS[deed]
        if not e then return 1, nil, nil end
        d3 = d3 or e.d3
        local n = tonumber(d3)
        local tier = type(e.t) == "function" and e.t(n or 0, d2) or e.t or 1
        return tier, Fill(e.o, name, d2, d3), Fill(e.w, nil, d2, d3)
    end
    if kind == "first" then
        local f = M.FIRSTS[d2 or ""]
        if not f then return 1, nil, nil end
        local a, b = Split(d3)   -- the first's own subject (a city, a skill and its step)
        local sub = function(s) return (s:gsub("%%([23])", { ["2"] = a or "", ["3"] = b or "" })) end
        return f.t or 1, Fill(sub(f[1]), name), sub(f[2])
    end
    local e = T[kind]
    if not e then return 1, nil, nil end
    local offer = e.offer
    if kind == "class" then
        local lv = tonumber(d2)
        offer = class and M.CLASS[class] and lv and M.CLASS[class][lv]
    elseif kind == "mile" then
        offer = M.LEVELS[tonumber(d2) or 0]
    elseif kind == "run" and d3 then
        offer = "Good run with %s: " .. d3
    end
    local lv = (kind == "mile" or kind == "class") and tonumber(d2) or 0
    return M.LEVEL_TIER[lv] or 1, Fill(offer, name, d2, d3), Fill(e.why, nil, d2, d3)
end

local function Clean(s, n) return (tostring(s or ""):gsub("[|~%%\n]", ""):sub(1, n or 40)) end
local function Fields(d) return (tostring(d or ""):gsub("[|%%\n]", ""):sub(1, 80)) end   -- keeps the "~" between fields
local function Detail(...)
    local t = { ... }
    for i = 1, select("#", ...) do t[i] = Clean(t[i]) end
    return (table.concat(t, "~"):gsub("~+$", ""))
end
M.Detail = Detail

---------------------------------------------------------------------------
-- Saved: db.mugs
---------------------------------------------------------------------------
local store
local function Store()
    if not db then return nil end
    local m = type(db.mugs) == "table" and db.mugs or {}
    db.mugs = m
    m.v = 1
    -- next version: reach (ladders by value), n (plain counters), mo (once a
    -- month: "YYYY-MM" per moment), log (the last LOG mugs, given and received)
    -- sk (3.10.1): this character's skills as the skill-up lines tell them
    -- wp (3.10.1): who runs Warpath, by first name: the last time any
    -- Warpath message came from them (M.Heard)
    -- wait (3.10.5): offers waiting for a calm moment; out: notes of your own
    -- waiting for you to be out of an instance, or for someone to hear them
    for _, k in ipairs({ "counts", "pairs", "firsts", "rungs", "lv", "reach", "n", "mo", "log", "sk", "wp", "wait", "out" }) do
        m[k] = type(m[k]) == "table" and m[k] or {}
    end
    return m
end

-- the stat keeper's per-moment counts: fired, offered, raised, declined,
-- timed out (and got: arrived from someone else)
local WHAT = { fired = 1, offered = 2, raised = 3, declined = 4, ["timed out"] = 5, got = 6 }
function M.Count(kind, what)
    if not (store and kind and WHAT[what]) then return end
    local k = kind:match("^rung:") and "rung" or kind
    local parts = {}
    for n in tostring(store.counts[k] or ""):gmatch("%d+") do parts[#parts + 1] = tonumber(n) end
    for i = 1, 6 do parts[i] = parts[i] or 0 end
    parts[WHAT[what]] = parts[WHAT[what]] + 1
    store.counts[k] = table.concat(parts, ",", 1, 6)
end
function M.Counts(kind)
    local s = store and store.counts[kind]
    if not s then return nil end
    local t, i = {}, 0
    for n in s:gmatch("[^,]+") do i = i + 1 t[i] = tonumber(n) end
    return { fired = t[1], offered = t[2], raised = t[3], declined = t[4], timedout = t[5], got = t[6] }
end

-- A pair's record: c class, g mugs you raised to them, r raised to you, f
-- first, l last. Cap PAIRS: the longest unseen goes, never one with mugs
-- (the counter by the war table is their sum).
function M.Pair(name, class, create)
    if not store then return nil end
    local rName, rCls = ResolveName(name)
    local full = Show(rName or name)
    local k = Key(full)
    if k == "" then return nil end
    local p = store.pairs[k]
    if not p and create then
        p = { n = full, g = 0, r = 0, f = time() }
        store.pairs[k] = p
        local n = 0
        for _ in pairs(store.pairs) do n = n + 1 end
        while n > M.PAIRS do
            local worst, wl
            for k2, x in pairs(store.pairs) do
                if k2 ~= k and (x.g or 0) + (x.r or 0) == 0 and (not wl or (x.l or 0) < wl) then worst, wl = k2, x.l or 0 end
            end
            if not worst then break end
            store.pairs[worst], n = nil, n - 1
        end
    end
    if p then
        p.c = class or rCls or p.c
        if Str(full) and full:find(" ", 1, true) then p.n = full end
    end
    return p
end

-- every pair's record, for the counter by the war table (Gesture.lua)
function M.Pairs() return store and store.pairs or {} end

-- this character's total mugs received (p.r)
function M.CharTotal()
    local n = 0
    for _, p in pairs(M.Pairs()) do n = n + (p.r or 0) end
    return n
end

-- mirror this character's totals into WarpathGlobal.mugChars
local function SyncGlobal()
    if not store then return end
    local g = ns.gdb
    local key = ns.myFull or ns.myName
    if type(g) ~= "table" or not key then return end
    g.mugChars = type(g.mugChars) == "table" and g.mugChars or {}
    local r, gv = 0, 0
    for _, p in pairs(store.pairs) do
        r = r + (p.r or 0)
        gv = gv + (p.g or 0)
    end
    local cls = Str(select(2, Get(UnitClass, "player")))
    local prev = g.mugChars[key]
    g.mugChars[key] = { r = r, g = gv, c = cls or (type(prev) == "table" and prev.c) or nil }
end
M.SyncGlobal = SyncGlobal

-- account-wide mugs received (sum of r across WarpathGlobal.mugChars)
function M.Total()
    local g = ns.gdb
    if type(g) == "table" and type(g.mugChars) == "table" then
        local n = 0
        for _, c in pairs(g.mugChars) do
            if type(c) == "table" then n = n + (c.r or 0) end
        end
        return n
    end
    return M.CharTotal()
end

function M.Record(who, kind, dir)
    local p = M.Pair(who.name, who.class, true)
    if not p then return end
    if dir == "got" then p.r = (p.r or 0) + 1 else p.g = (p.g or 0) + 1 end
    p.l = time()
    SyncGlobal()
    -- 50 mugs with the same player, both ways (once: it can only pass 50 once)
    if (p.g or 0) + (p.r or 0) == 50 and M.Moment then M.Moment("mugs50", { name = who.name, class = who.class }) end
end

-- The reason log (FINAL.md section 6): the last LOG mugs, given ("g") and
-- received ("r"): "time|dir|who|kind|detail|tier|back". Internal for now; the
-- stat keeper reads it at reviews (M.ReadLog).
M.LOG = 200
function M.Log(dir, who, kind, detail, tier, back)
    if not (store and type(who) == "table") then return end
    local log = store.log
    log[#log + 1] = table.concat({ time(), dir == "got" and "r" or "g", (tostring(who.name or ""):gsub("[|~%%\n]", ""):sub(1, 40)),
        (tostring(kind or ""):gsub("[|%%\n]", ""):sub(1, 16)), (tostring(detail or ""):gsub("[|%%\n]", ""):sub(1, 80)),
        tonumber(tier) or 1, back and "1" or "0" }, "|")
    while #log > M.LOG do table.remove(log, 1) end
end
-- M.ReadLog(i) -> { t, dir ("g"/"r"), who, kind, detail, tier, back }; i = 1 oldest
function M.ReadLog(i)
    local s = store and store.log[i]
    if type(s) ~= "string" then return nil end
    local t, dir, who, kind, detail, tier, back = s:match("^(%d+)|([gr])|([^|]*)|([^|]*)|([^|]*)|(%d)|?([01]?)$")
    if not t then return nil end
    return { t = tonumber(t), dir = dir, who = who, kind = kind, detail = detail, tier = tonumber(tier), back = back == "1" }
end

---------------------------------------------------------------------------
-- Who runs Warpath 3.10+ (mug-capable peers). Stored account-wide in
-- WarpathGlobal.mugPeers, keyed by full normalized name ("firstlast"), with
-- version gating (>= 3.10.0) and a 30-day TTL so old clients, uninstalled
-- players, and unrelated players sharing a first word never cause false offers.
---------------------------------------------------------------------------
M.WP_CAP = 400
M.WP_TTL = 30 * 86400
M.MIN_VER = "3.10.0"
local oldPeers = {}   -- full key -> true when explicitly seen on Warpath < 3.10.0

local function Peers()
    local g = ns.gdb
    if type(g) == "table" then
        g.mugPeers = type(g.mugPeers) == "table" and g.mugPeers or {}
        return g.mugPeers
    end
    return store and store.wp or nil
end
M.Peers = Peers

local function PeerFresh(e, now)
    local t, v
    if type(e) == "table" then t, v = tonumber(e.t) or 0, Str(e.v)
    elseif type(e) == "number" then t = e
    else return false end
    if t <= 0 or (now - t) > M.WP_TTL then return false end
    if v and ns.VersionOlder and ns.VersionOlder(v, M.MIN_VER) then return false end
    return true
end

M.newGuild = {}
function M.Heard(name, ver)
    if not Str(name) then return end
    local r = ResolveName(name) or Show(name)
    if IsMe(r) then return end
    local k = Key(r)
    if k == "" then return end
    local peers = Peers()
    if not peers then return end
    if ver ~= nil then
        ver = Str(ver)
        if not ver or (ns.VersionOlder and ns.VersionOlder(ver, M.MIN_VER)) then
            oldPeers[k] = true
            peers[k] = nil
            return
        end
        oldPeers[k] = nil
    else
        oldPeers[k] = nil
    end
    local now = time()
    local prev = peers[k]
    local keepVer = ver or (type(prev) == "table" and Str(prev.v)) or nil
    peers[k] = { t = now, v = keepVer }
    local fresh = M.newGuild[k]   -- joined your guild before you knew they run Warpath
    if fresh then M.newGuild[k] = nil M.Moment("guild", fresh) end
    if prev then return end
    local n = 0
    for k2, e in pairs(peers) do
        if not PeerFresh(e, now) then peers[k2] = nil else n = n + 1 end
    end
    while n > M.WP_CAP do
        local worst, wt
        for k2, e in pairs(peers) do
            local et = type(e) == "table" and (tonumber(e.t) or 0) or (tonumber(e) or 0)
            if k2 ~= k and (not wt or et < wt) then worst, wt = k2, et end
        end
        if not worst then break end
        peers[worst], n = nil, n - 1
    end
end

function M.HasWarpath(name)
    if not Str(name) then return false end
    local r = ResolveName(name) or Show(name)
    if IsMe(r) then return false end
    local k = Key(r)
    if k == "" then return false end
    if oldPeers[k] then return false end
    local peers = Peers()
    if peers and PeerFresh(peers[k], time()) then return true end
    return Ally(r) ~= nil
end

---------------------------------------------------------------------------
-- The gate
---------------------------------------------------------------------------
local session = { n = 0, last = -1e9, pair = {}, no = {}, muted = {}, fired = {}, lv = {}, gave = {}, backAt = {},
    inManual = {}, inMoment = {}, manualSent = {}, mugAt = {}, drinkAt = {}, unsaid = {}, withYou = {}, round = {}, backs = {}, party = {} }
M.session = session

local function InCombat()
    return (InCombatLockdown and InCombatLockdown()) or Get(UnitAffectingCombat, "player") and true or false
end
M.InCombat = InCombat

-- waits: it can wait (M.WaitFor), so the limits that keep small talk small
-- (one a companion per PAIR_GAP, SESSION a session) don't hold it back.
-- A keg (tier 3) doesn't wait out the GAP since the last card (Joe, Dec 22).
local function Allowed(kind, who, waits, tier)
    -- rungs: your own ladders count as firsts, a pair's as time together
    local deed = kind:match("^do:(%w+)$")
    local e = T[kind:match("^rung:p") and "reunion" or kind:match("^rung:") and "first" or deed and "deed" or kind]
    if not (cfg and e) then return false, "unknown" end
    if not cfg.mugOn then return false, "off" end
    if e.group and cfg[e.group] == false then return false, "switch" end
    if session.muted[kind] then return false, "muted" end
    if InCombat() then return false, "combat" end
    local insideOk = waits or e.inside or (deed and M.INSIDE_DEEDS[deed])
    if S.inInstance and not insideOk then return false, "inside" end
    local now = GetTime()
    if not waits then
        if session.n >= M.SESSION then return false, "session" end
        local t = session.pair[Key(who.name)]
        if t and now - t < M.PAIR_GAP then return false, "pair" end
    end
    if (tier or 1) < 3 and now - session.last < M.GAP then return false, "gap" end
    return true
end
M.Allowed = Allowed

local waiting = {}   -- moments fired in the current PICK window
local function Rank(c)
    if c.kind:match("^rung:") or c.kind:match("^do:") then
        return c.tier == 3 and 2 or c.tier == 2 and 5 or 6
    end
    return (T[c.kind] or { rank = 99 }).rank
end

-- The list of offers that wait (db.mugs.wait: it lasts through a /reload).
M.LIST_MAX = 30
local function Enqueue(c, secs)
    local list, now = store.wait, time()
    local k = Key(c.who.name)
    for _, e in ipairs(list) do
        if e.k == c.kind and e.d == (c.detail or "") and Key(e.n) == k then return end
    end
    list[#list + 1] = { k = c.kind, n = c.who.name, c = c.who.class, d = c.detail or "", t = c.t or now, w = secs, r = c.tier or 1 }
    while #list > M.LIST_MAX do   -- full: the smallest goes, the oldest of those
        local out = 1
        for i, e in ipairs(list) do if (e.r or 1) < (list[out].r or 1) then out = i end end
        table.remove(list, out)
    end
end

-- Someone in your guild or an ally who has logged off: a mug can't reach
-- them, so theirs waits until they're back.
local function Away(name)
    if InGroup(name) then return false end
    local r = ResolveName(name) or name
    if ns.Allies and ns.Allies.Online and ns.Allies.Online(r) then return false end
    if Get(IsInGuild) and ns.Roster and not ns.Roster.loaded then return true end   -- not known yet (just logged in)
    if Guildmate(r) then return ns.Roster.Online(r) == false end
    if Ally(r) then return true end
    local with = session.withYou[Key(r)]   -- a stranger you grouped with takes a mug only for a while (M.LATELY)
    return not (with and GetTime() - with < M.LATELY)
end

-- What's waiting and may be offered now. open: a card is up (or about to be),
-- so these join it. A keg opens one, and the rest come with it.
local function Ready(open)
    local out, now = {}, time()
    local list = store.wait
    for _, e in ipairs(list) do
        if not open and type(e) == "table" and (tonumber(e.r) or 1) >= 3 and Str(e.k) and Str(e.n)
            and now - (tonumber(e.t) or 0) <= (tonumber(e.w) or 0) and not Away(e.n)
            and Allowed(e.k, { name = e.n }, true, 3) then open = true end
    end
    for i = #list, 1, -1 do
        local e = list[i]
        if type(e) ~= "table" or not (Str(e.k) and Str(e.n)) or now - (tonumber(e.t) or 0) > (tonumber(e.w) or 0) then
            table.remove(list, i)
        elseif not Away(e.n) then
            local who = { name = e.n, class = Str(e.c) }
            local ok, why = Allowed(e.k, who, true)
            if why == "off" or why == "switch" or why == "muted" or why == "unknown" then table.remove(list, i)
            elseif ok or (open and why == "gap") then
                local tier, line, w = M.Words(e.k, e.d, M.FirstName(e.n), who.class)
                if line then table.insert(out, 1, { kind = e.k, who = who, detail = e.d, tier = tier, line = line, why = w, t = e.t, w = e.w }) end
                table.remove(list, i)
            end
        end
    end
    return out
end

-- One card, one row a moment: "good run" and a dungeon's first clear say
-- little beside anything else about the same person.
M.SMALL_TALK = { run = true, bg = true, ["do:dgclear"] = true, ["do:bgfirst"] = true }
local function Trim(list, shown)
    local best = {}
    for _, c in ipairs(list) do
        local k = Key(c.who.name)
        if not M.SMALL_TALK[c.kind] then best[k] = c
        elseif not best[k] then best[k] = c end
    end
    local out = {}
    for _, c in ipairs(list) do
        local k = Key(c.who.name)
        if not M.SMALL_TALK[c.kind] or (best[k] == c and not (shown and shown[k])) then out[#out + 1] = c end
    end
    return out
end

local function ByRank(a, b)
    if (a.tier or 1) ~= (b.tier or 1) then return (a.tier or 1) > (b.tier or 1) end   -- the big ones on top
    local ra, rb = Rank(a), Rank(b)
    if ra ~= rb then return ra < rb end
    return (a.n or 0) < (b.n or 0)
end

local function Pick()
    local list = waiting
    waiting = {}
    if not store then return end
    local G = ns.Gesture
    local open = G and G.OfferOpen and G.OfferOpen() or nil   -- who's on the card that's up, or nil
    local now, keg = {}, false
    for _, c in ipairs(list) do if (c.tier or 1) >= 3 and Allowed(c.kind, c.who, true, 3) then keg = true end end
    for _, c in ipairs(list) do
        local secs = M.WaitFor(c.kind, c.tier, c.detail)
        local ok, why = Allowed(c.kind, c.who, secs ~= nil, c.tier)
        if c.kind == "do:welcome" or c.kind == "do:joined" then
            if ok then now[#now + 1] = c else M.Hold(c) end   -- a welcome has its own wait
        elseif ok or ((open or keg) and why == "gap") then
            c.w = secs
            now[#now + 1] = c
        elseif secs and (why == "combat" or why == "gap") then
            Enqueue(c, secs)
        end
    end
    if #now == 0 then return end
    for _, c in ipairs(Ready(open or keg)) do now[#now + 1] = c end
    now = Trim(now, open)
    if #now == 0 then return end
    for i, c in ipairs(now) do c.n = i end
    table.sort(now, ByRank)
    if M.OfferAll(now, open ~= nil) == false then
        for _, c in ipairs(now) do
            if c.w then Enqueue(c, c.w) elseif c.kind == "do:welcome" or c.kind == "do:joined" then M.Hold(c) end
        end
        return
    end
    return now[1]
end

-- Each second: what waits comes out at the first calm moment.
function M.WaitTick()
    if not store or #store.wait == 0 or #waiting > 0 then return end
    local G = ns.Gesture
    local open = G and G.OfferOpen and G.OfferOpen() or nil
    local now = Ready(open)
    if #now == 0 then return end
    for i, c in ipairs(now) do c.n = i end
    table.sort(now, ByRank)
    if M.OfferAll(now, open ~= nil) == false then
        for _, c in ipairs(now) do Enqueue(c, c.w) end
    end
end

-- One moment, one round: one mug each way (Joe, Dec 28: "it seems weird that
-- he can raise back again and I can cheers... again"). When you both have an
-- offer about each other for the same thing, the first mug takes the other's
-- offer away (Raise back is the answer), and if you had both raised, theirs is
-- the Cheers. The same thing: the same moment, or, in SHARED, one event that
-- each side may name its own way. A bigger moment of theirs keeps its offer.
M.ROUND, M.ROUND_OWN = 600, 120   -- seconds a shared event / the same news on both sides is one round
M.SHARED = { join = "meet", reunion = "meet", anniv = "meet", duel = "duel", record = "record", tonight = "tonight",
    inn = "inn", fought = "fought", fell = "fell", ally = "ally", mugs50 = "mugs50",
    run = "run", ["do:dgclear"] = "run", ["do:raidclear"] = "run", ["do:fast"] = "run", bg = "bg", ["do:bgfirst"] = "bg",
    ["do:wipes3"] = "wipes3", ["rung:pruns"] = "pruns", ["rung:phours"] = "phours" }
-- a favour one of you did: a second one is another favour
M.ONE_WAY = { rez = true, avenged = true, guild = true, ["do:welcome"] = true, ["do:joined"] = true, [""] = true }
local function RoundKey(name, kind, detail)   -- key, shared
    if M.ONE_WAY[kind] then return nil end
    local g, sub = M.SHARED[kind], Split(detail)
    if g == "run" or g == "bg" then return Key(name) .. "|" .. g .. ":" .. Key(sub or ""), true end   -- another dungeon is another round
    if g then return Key(name) .. "|" .. g, true end
    if kind == "lvl" or kind == "mile" or kind == "class" then return Key(name) .. "|lvl:" .. (sub or ""), false end
    if kind:match("^do:") then return Key(name) .. "|" .. kind .. ":" .. (sub or ""), false end   -- 61 min in the queue or 63
    return Key(name) .. "|" .. kind .. ":" .. (detail or ""), false
end
local function Recent(at, secs) return at and GetTime() - at < secs or false end

-- One round for the whole group (Joe, Dec 28: "I feel like we should all share
-- a round", "he's really sending a MUG to ALL of us for our first onyxia").
-- Raised to two or more for something you all did, a mug brings the list of
-- who it went to (M|g). Everyone on it drops their own offers about the
-- others and answers this one instead. A keg (a raid's first clear) is shared
-- by all: Join in is a Cheers to everyone, and the group clinks. Anything
-- smaller goes back to the one who raised, and that's it (Joe, Dec 28: "It
-- feels weird that EVERYONE gets to participate ... thats a lot, no?").
-- An older Warpath ignores the list and answers as it always did.
M.GROUP = { run = true, bg = true, record = true, tonight = true, inn = true, fought = true, fell = true, wipes3 = true }
local function EventKey(kind, detail)
    local g = M.SHARED[kind]
    if not (g and M.GROUP[g]) then return nil end
    return g .. ((g == "run" or g == "bg") and ":" .. Key((Split(detail)) or "") or "")
end
-- The keg's round and a smaller one for the same thing are kept apart: an
-- answer to one isn't an answer to the other.
local function Party(kind, detail, tier)
    local ev = EventKey(kind, detail)
    ev = ev and ((tier or 1) >= 3 and "keg:" or "mug:") .. ev
    local p = ev and session.party[ev]
    return p and Recent(p.at, M.ROUND) and p or nil, ev
end
function M.BigRound(kind, detail, tier) return (tier or 1) >= 3 and Party(kind, detail, 3) ~= nil end
local function JoinParty(kind, detail, tier, people, by)
    local p, ev = Party(kind, detail, tier)
    if not ev then return nil end
    if (tier or 1) < 3 and Party(kind, detail, 3) then return nil end   -- the keg covers it
    p = p or { tier = 1, who = {}, got = {}, gave = {}, by = by }
    session.party[ev] = p
    p.at, p.tier = GetTime(), math.max(p.tier, tier or 1)
    for _, w in ipairs(people) do p.who[Key(w.name)] = p.who[Key(w.name)] or { name = w.name, class = w.class } end
    return p
end
-- A mug of the round went to name, or came from them.
local function Mark(what, name, kind, detail, tier)
    local p = Party(kind, detail, tier)
    if p and p.who[Key(name)] then p[what][Key(name)] = true end
end
-- The others in the round you haven't raised one to, but for those in `but`.
function M.RoundMates(kind, detail, but, tier)
    local p, out, skip = Party(kind, detail, tier), {}, {}
    if not p then return out end
    for _, s in ipairs(but or {}) do skip[Key(s.name)] = true end
    for k, w in pairs(p.who) do
        if not skip[k] and not p.gave[k] then out[#out + 1] = w end
    end
    table.sort(out, function(a, b) return a.name < b.name end)
    return out
end
-- How many are in, you too; whether that's everyone (told once a round); the
-- others who are in, if you are and the group hasn't clinked yet; the round.
function M.RoundIn(kind, detail)
    local p = Party(kind, detail, 3)
    if not p then return 0, false end
    local n, all, gave, who = 1, 1, true, {}
    for k, w in pairs(p.who) do
        all = all + 1
        if p.got[k] then n = n + 1 who[#who + 1] = { name = w.name, class = w.class, tier = 1 } end
        gave = gave and p.gave[k]
    end
    table.sort(who, function(a, b) return a.name < b.name end)
    local open = gave and n >= 3 and not p.done
    return n, open and n == all, open and who or nil, p
end
function M.RoundCheered(kind, detail)
    local p = Party(kind, detail, 3)
    if p then p.done = true end
end
function M.InRound(kind, detail, name)
    local p = Party(kind, detail, 3)
    return p and p.who[Key(name)] ~= nil or false
end
-- Their mug came: your offers for the same thing go, on the card and waiting.
local function Withdraw(key, tier)
    local function Mine(c) return (c.tier or 1) <= tier and RoundKey(c.who.name, c.kind, c.detail) == key end
    for i = #waiting, 1, -1 do if Mine(waiting[i]) then table.remove(waiting, i) end end
    for i = #store.wait, 1, -1 do
        local e = store.wait[i]
        if type(e) == "table" and Str(e.k) and Str(e.n) and (tonumber(e.r) or 1) <= tier and RoundKey(e.n, e.k, e.d) == key then
            table.remove(store.wait, i)
        end
    end
    local G = ns.Gesture
    if G and G.Withdraw then G.Withdraw(Mine) end
end
M.Withdraw = Withdraw

-- Something worth a mug happened with who = { name, class }. detail: the
-- moment's fields (M.Detail). Fired moments are counted even when the gate
-- turns them away, so the stat keeper sees what really happens.
function M.Moment(kind, who, detail)
    if not (store and type(who) == "table" and Str(who.name)) then return end
    local rName, rCls = ResolveName(who.name)
    local full = Show(rName or who.name)
    if not Str(full) or IsMe(full) then return end
    local cls = Str(who.class) or rCls
    -- the HUD line names them by first name (AD 23:16Z: glanceable, no lone
    -- word on a second line); the full name is in the block's hover and the receipt
    local tier, line, why = M.Words(kind, detail, M.FirstName(full), cls)
    if not line then return end
    M.Count(kind, "fired")
    -- only a player with Warpath 3.10+ is offered a mug (Joe 22:52Z Dec 19)
    if not M.HasWarpath(full) then
        M.noWarpath = (M.noWarpath or 0) + 1
        if kind == "guild" then M.newGuild[Key(full)] = { name = full, class = cls } end   -- offered once their Warpath speaks
        return
    end
    local rk, shared = RoundKey(full, kind, detail)
    local r = shared and session.round[rk]
    if r and Recent(r.got, M.ROUND) and (tier or 1) <= (r.tier or 1) then return end   -- they raised one for it already
    for t = 3, 1, -2 do   -- you're in one round for it: the keg's, or the smaller one
        local party = Party(kind, detail, t)
        if party and party.who[Key(full)] and (tier or 1) <= party.tier then return end
    end
    waiting[#waiting + 1] = { kind = kind, who = { name = full, class = cls }, detail = detail,
        tier = tier, line = line, why = why, at = GetTime() }
    if #waiting == 1 and C_Timer and C_Timer.After then C_Timer.After(M.PICK, Pick) end
end
M.Pick = Pick

-- 3.10.1 fix (Joe 22:56Z Dec 19, "they upgraded and we didn't get their
-- welcome"; then "it came through really delayed"): a welcome heard while
-- the gate was shut waits (WELCOME_HOLD) and is offered the moment the gate
-- opens. Welcomes are tracked account-wide in WarpathGlobal.mugWelc so alts
-- never re-offer an already-welcomed peer.
M.WELCOME_HOLD = 1800
local held = {}   -- welcome key -> the moment
M.held = held
local function WelId(detail, fallback)
    local raw = (Str(detail) and detail ~= "") and detail or fallback
    return Key(raw), FirstKey(raw)
end
local function WelKey(c)
    local fk = WelId(c.detail, c.who and c.who.name)
    return "welc:" .. fk
end
local function WelcomeSeen(detail, fallback)
    local fk, first = WelId(detail, fallback)
    if fk == "" then return false end
    local g = ns.gdb
    if type(g) == "table" and type(g.mugWelc) == "table" and g.mugWelc[fk] then return true end
    if store and (store.firsts["welc:" .. fk] or (first ~= "" and first == fk and store.firsts["welc:" .. first])) then return true end
    return false
end
local function MarkWelcomed(detail, fallback)
    local fk = WelId(detail, fallback)
    if fk == "" then return end
    local now = time()
    if store then store.firsts["welc:" .. fk] = now end
    local g = ns.gdb
    if type(g) == "table" then
        g.mugWelc = type(g.mugWelc) == "table" and g.mugWelc or {}
        g.mugWelc[fk] = now
    end
end
function M.Hold(c)
    if not store or WelcomeSeen(c.detail, c.who and c.who.name) then return end
    local _, why = Allowed(c.kind, c.who)
    if why == "off" or why == "switch" or why == "muted" or why == "unknown" then return end
    local k = WelKey(c)
    local old = held[k]
    c.heldAt = old and old.heldAt or GetTime()
    held[k] = c
end
function M.HeldTick()
    if not store or next(held) == nil then return end
    local now = GetTime()
    local today = date("%Y-%m-%d")
    if store.n.welK ~= today then store.n.welK, store.n.welN = today, 0 end
    for k, c in pairs(held) do
        if WelcomeSeen(c.detail, c.who and c.who.name) or now - c.heldAt > M.WELCOME_HOLD then held[k] = nil end
    end
    if (store.n.welN or 0) >= M.WELCOME_DAY then return end
    for k, c in pairs(held) do
        if Allowed(c.kind, c.who) then
            if M.Offer(c) ~= false then held[k] = nil end
            return
        end
    end
end

-- list: the moments for one card (Gesture.lua groups and draws them).
-- join: they're added to the card that's up.
function M.OfferAll(list, join)
    local G = ns.Gesture
    if not (G and G.OfferMany) or G.OfferMany(list, join) == false then return false end
    if not join then session.n, session.last = session.n + 1, GetTime() end
    for _, c in ipairs(list) do
        if (c.kind == "do:welcome" or c.kind == "do:joined") and store then   -- each account's welcome is offered once
            local today = date("%Y-%m-%d")
            if store.n.welK ~= today then store.n.welK, store.n.welN = today, 0 end
            MarkWelcomed(c.detail, c.who and c.who.name)
            store.n.welN = (store.n.welN or 0) + 1
        end
        session.pair[Key(c.who.name)] = GetTime()
    end
    return true
end
function M.Offer(c)
    local G = ns.Gesture
    return M.OfferAll({ c }, G and G.OfferOpen and G.OfferOpen() ~= nil)
end

-- A card you couldn't answer (it ran out in a fight, or was up at a /reload
-- or logout): what's left on it goes back to waiting, with its own date.
function M.Requeue(rows)
    if not store then return end
    for _, r in ipairs(rows or {}) do
        local secs = not r.done and M.WaitFor(r.kind, r.tier, r.detail)
        if r.kind == "do:welcome" or r.kind == "do:joined" then secs = nil end   -- offered once
        if secs then
            for _, who in ipairs(r.people) do Enqueue({ kind = r.kind, who = who, detail = r.detail, tier = r.tier, t = r.t }, secs) end
        end
    end
end

-- the offer's answers (Gesture.lua): three "Not now"s in a row mute it
function M.Answered(kind, what)
    M.Count(kind, what)
    if what == "declined" then
        session.no[kind] = (session.no[kind] or 0) + 1
        if session.no[kind] >= M.NO_MUTE then session.muted[kind] = true end
    elseif what == "raised" then
        session.no[kind] = 0
    end
end

---------------------------------------------------------------------------
-- Transport. M|r raise, M|n note. Plain whispers and group/guild messages
-- under Warpath's own prefix (Share.lua routes them here); an ally's go in
-- AlliesSync's envelope. Fields are length- and pattern-checked.
---------------------------------------------------------------------------
local function MyClass() local _, c = Get(UnitClass, "player") return Str(c) or "" end

local function Send(to, body)
    local target = ResolveName(to) or Show(to)
    if not Str(target) or IsMe(target) then return false end
    local ally = Ally(target)
    if ally and ns.Allies and ns.Allies.On and ns.Allies.On() and ns.AlliesSync and ns.AlliesSync.Mug then
        return ns.AlliesSync.Mug(ally, target, body)
    end
    local W = ns.Wire
    if not (W and W.Send) then return false end
    return W.Send(C.PROTO .. "|" .. body, "WHISPER", target, W.LIVE, nil, "MG")
end

-- Per-target manual send cooldown check
function M.CanSendManual(name)
    if not Str(name) then return false, 0 end
    local at = session.manualSent[Key(ResolveName(name) or name)]
    if at then
        local left = M.MANUAL_SEND_CD - (GetTime() - at)
        if left > 0 then return false, math.ceil(left) end
    end
    return true, 0
end

function M.HoldManual(name) session.manualSent[Key(ResolveName(name) or name)] = GetTime() end

-- Raise (or raise back) to who: the gesture, by whisper
function M.Send(who, kind, detail, back, tier)
    if not (who and Str(who.name)) then return false end
    local rName, rCls = ResolveName(who.name)
    local target = Show(rName or who.name)
    if not Str(target) or IsMe(target) then return false end
    local body = ("M|r|%d|%d|%s|%s|%s"):format(tier or 1, back and 1 or 0, Clean(kind, 16), Fields(detail), MyClass())
    local ok = Send(target, body)
    if not ok then return false end
    local outWho = { name = target, class = Str(who.class) or rCls }
    M.Log("gave", outWho, kind, detail, tier, back)
    local rk = RoundKey(target, kind, detail)
    if rk then
        session.round[rk] = session.round[rk] or {}
        session.round[rk].gave = GetTime()
        Mark("gave", target, kind, detail, tier)
    end
    -- 3.10.2 (Joe 03:31Z Dec 20): a mug you raise waits BACK_WAIT for one back
    if not back then
        session.gave[Key(target)] = { at = GetTime(), tier = tier or 1 }
        if kind == "toast" then session.manualSent[Key(target)] = GetTime() end
    end
    return true
end

-- Who a round goes to, ahead of its mugs: M|g|tier|kind|detail|name;name.
-- Once to the group; by whisper when there's no group left or it's long.
function M.SendRound(people, kind, detail, tier)
    if #people < 2 or not JoinParty(kind, detail, tier, people) then return end
    local head = ("M|g|%d|%s|%s|"):format(tier or 1, Clean(kind, 16), Fields(detail))
    local lists, cur = {}, ""
    for _, w in ipairs(people) do
        local n = Show(ResolveName(w.name) or w.name)
        if #head + #cur + #n > 145 then lists[#lists + 1], cur = cur, "" end
        cur = cur == "" and n or cur .. ";" .. n
    end
    lists[#lists + 1] = cur
    local W, ch = ns.Wire, GroupChannel()
    if ch and #lists == 1 and W and W.Send then W.Send(C.PROTO .. "|" .. head .. cur, ch, nil, W.LIVE, nil, "MG") return end
    for _, w in ipairs(people) do
        local target = Show(ResolveName(w.name) or w.name)
        if Str(target) and not IsMe(target) then
            for _, l in ipairs(lists) do Send(target, head .. l) end
        end
    end
end
local function OnRound(sender, rest, channel)
    local tier, kind, detail, names = rest:match("^([123])|([%w:]+)|([^|]*)|([^|]+)$")
    if not (tier and EventKey(kind, detail)) then M.dropped = (M.dropped or 0) + 1 return end
    local people, me = {}, channel == "WHISPER" or channel == "ALLY"
    local function Add(n)
        local full = Show(ResolveName(n) or n)
        if Str(full) and IsMe(full) then me = true end
        if not Str(full) or IsMe(full) or #people >= 40 then return end
        -- only people you were with: a name on a list isn't enough to raise one to.
        -- The one who raised it may be a guildmate or ally who wasn't there (Joe, Dec 30: Karoney)
        local u, k = InGroup(full), Key(full)
        if not (u or session.withYou[k] or n == sender) then return end
        local _, cls = ResolveName(full)
        people[#people + 1] = { name = full, class = u and u.class or cls }
    end
    Add(sender)
    for n in names:gmatch("[^;]+") do Add(n) end
    if not me or #people < 2 then return end   -- not for you, or just them and you: a mug like any other
    tier = tonumber(tier)
    if not JoinParty(kind, detail, tier, people, Key(sender)) then return end
    for _, w in ipairs(people) do
        local key = RoundKey(w.name, kind, detail)
        local r = key and session.round[key]
        if r and Recent(r.got, 10) and r.tier == tier then Mark("got", w.name, kind, detail, tier) end   -- its mug beat the list here
        if key then M.Withdraw(key, tier) end
    end
    if ns.Gesture and ns.Gesture.RoundCame then ns.Gesture.RoundCame(kind, detail) end
end

-- Notes of your own that wait (db.mugs.out): made inside an instance, or big
-- ones with nobody there to hear. Until 3.10.5 a sender told at most 3 an hour,
-- which could lose a legendary to three jokes; the other side's list sorts
-- them now.
M.OUTBOX, M.OUT_KEEP = 20, 7 * 86400
local function Keep(kind, detail, tier)
    local out = store and store.out
    if not out then return end
    for _, o in ipairs(out) do if o.k == kind and o.d == (detail or "") then return end end
    out[#out + 1] = { k = kind, d = detail or "", r = tier or 1, t = time() }
    while #out > M.OUTBOX do   -- full: the smallest goes, the oldest of those
        local low = 1
        for i, o in ipairs(out) do if (o.r or 1) < (out[low].r or 1) then low = i end end
        table.remove(out, low)
    end
end

-- Is someone with Warpath there to hear a note?
local function Audience()
    for _, p in ipairs(Units()) do if M.HasWarpath(p.name) then return true end end
    local R = ns.Roster
    if cfg and cfg.share and Get(IsInGuild) and R and R.loaded then
        for k, on in pairs(R.online) do
            if on and R.names[k] and not IsMe(R.names[k]) and M.HasWarpath(R.names[k]) then return true end
        end
    end
    return #M.WelcomeAllies() > 0
end
M.Audience = Audience

-- A note of your own first, rung, level or deed: to your group, your guild
-- (with sharing on) and allies online (with ally sharing on). Your place
-- goes with it, so a guildmate or ally can tell they're with you.
function M.Tell(kind, detail)
    local W = ns.Wire
    if not (W and W.Send) or (cfg and cfg.mugOn == false) then return 0 end
    local deed = kind:match("^do:(%w+)$")
    local insideOk = kind == "lvl" or kind == "first" or (deed and M.INSIDE_DEEDS[deed])
    local tier = kind == "lvl" and (M.LEVEL_TIER[tonumber(detail) or 0] or 1) or (M.Words(kind, detail))
    if (S.inInstance and not insideOk) or ((tier or 1) >= 2 and not Audience()) then
        Keep(kind, detail, tier)
        return 0
    end
    local map, x, y = Pos()
    local body = ("M|n|%s|%s|%s|%s|%s|%s"):format(Clean(kind, 16), Fields(detail), MyClass(),
        map or 0, x and ("%.4f"):format(x) or "", y and ("%.4f"):format(y) or "")
    local sent = 0
    local gch = GroupChannel()
    if gch then
        W.Send(C.PROTO .. "|" .. body, gch, nil, W.NORMAL, nil, "MN")
        sent = sent + 1
    end
    local sentGuild = false
    if cfg and cfg.share and Get(IsInGuild) then
        W.Send(C.PROTO .. "|" .. body, "GUILD", nil, W.NORMAL, nil, "MN")
        sent = sent + 1
        sentGuild = true
    end
    if cfg and cfg.allyShare ~= false and ns.Allies and ns.AlliesSync and ns.AlliesSync.Mug then
        for _, p in ipairs(ns.Allies.List()) do
            if p.st == "ok" and p.key then
                for _, c in pairs(p.chars or {}) do
                    if Str(c.n) and ns.Allies.Online(c.n) and not InGroup(c.n) and not (sentGuild and Guildmate(c.n)) then
                        if ns.AlliesSync.Mug(p, c.n, body) then sent = sent + 1 end
                    end
                end
            end
        end
    end
    return sent
end

-- Out of the instance: the notes that waited, biggest first. A big one with
-- nobody there stays (Tell keeps it again, with its own date).
local noneAt
function M.Flush()
    local out = store and store.out
    if S.inInstance or not out or #out == 0 then return end
    if noneAt and GetTime() - noneAt < 10 then return end   -- nobody was there a moment ago
    noneAt = nil
    local heardBy, list = Audience(), {}
    if not heardBy then noneAt = GetTime() end
    for i = #out, 1, -1 do
        local o = out[i]
        if type(o) ~= "table" or not Str(o.k) or time() - (tonumber(o.t) or 0) > M.OUT_KEEP then table.remove(out, i)
        elseif heardBy or (o.r or 1) < 2 then list[#list + 1] = table.remove(out, i) end
    end
    table.sort(list, function(a, b)
        if (a.r or 1) ~= (b.r or 1) then return (a.r or 1) > (b.r or 1) end
        return (a.t or 0) < (b.t or 0)
    end)
    for _, o in ipairs(list) do M.Tell(o.k, o.d) end
end

local arriveQ = {}   -- bounded queue of incoming mugs while in combat
local flushToken = 0
local scanDue = nil
local calm = 0       -- seconds out of combat with mugs still waiting

local function RecordGot(a)
    if (a.kind == "do:welcome" or a.kind == "do:joined") and not a.back then M.Welcomed(a.from) end
    M.Count(a.kind, "got")
    M.Log("got", a.from, a.kind, a.detail, a.tier, a.back)
    M.Record(a.from, a.kind, "got")
end

-- A mug of theirs, a the arrival. True: counted, and nothing to show.
local function OneRound(a, name)
    local key, shared = RoundKey(name, a.kind, a.detail)
    if not key then return false end
    local r = session.round[key] or {}
    session.round[key] = r
    local tier = a.tier or 1
    Mark("got", name, a.kind, a.detail, tier)
    if shared and Recent(r.got, M.ROUND) and tier <= (r.tier or 1) then   -- a second for it (their Warpath is older)
        RecordGot(a)
        if ns.Gesture and ns.Gesture.CounterRefresh then pcall(ns.Gesture.CounterRefresh) end
        return true
    end
    r.got, r.tier = GetTime(), tier
    Withdraw(key, tier)
    -- a second one raised for a small round that already has its mug: nothing to answer
    local p = not a.back and Party(a.kind, a.detail, tier)
    if p and not p.who[Key(name)] then p = nil end
    if p and tier < 3 and p.by and p.by ~= Key(name) then a.back = true end
    -- you both raised: theirs answers yours. A keg isn't answered by the small one you raised before it
    if not a.back and Recent(r.gave, shared and M.ROUND or M.ROUND_OWN) and not (p and tier >= 3 and not p.gave[Key(name)]) then
        a.back = true
        local k = Key(name)
        session.backAt[k], session.gave[k] = GetTime(), nil
    end
    return false
end

-- A mug too old to show, past the cap or waiting at logout isn't shown, but
-- it was raised to you: it still counts.
local function PruneArriveQ(now)
    now = now or GetTime()
    for i = #arriveQ, 1, -1 do
        if now - (arriveQ[i].at or 0) > M.ARRIVE_TTL then
            RecordGot(table.remove(arriveQ, i))
        end
    end
end

function M.QueuedCount()
    PruneArriveQ()
    return #arriveQ
end

-- Theirs, waiting out a fight, that you raise back to now (Gesture.lua): it
-- shows as "Cheers!" after. peek: only look.
function M.AnswerWaiting(name, peek)
    PruneArriveQ()
    local k = Key(ResolveName(name) or name)
    for _, a in ipairs(arriveQ) do
        if not a.back and Key(a.from.name) == k then
            if not peek then a.back = true end
            return a
        end
    end
end

local function EnqueueArrive(a)
    local now = GetTime()
    PruneArriveQ(now)
    local sk = Key(a.from.name)
    for _, e in ipairs(arriveQ) do
        if Key(e.from.name) == sk and e.kind == a.kind and e.detail == a.detail and (e.back and true or false) == (a.back and true or false) then
            e.tier = math.max(e.tier or 1, a.tier or 1)
            e.at = now
            RecordGot(a)   -- shown as one, counted as two
            return
        end
    end
    while #arriveQ >= M.ARRIVE_CAP do RecordGot(table.remove(arriveQ, 1)) end
    a.at = now
    arriveQ[#arriveQ + 1] = a
    if ns.Gesture and ns.Gesture.CounterRefresh then pcall(ns.Gesture.CounterRefresh) end
end

local function Land(a)
    RecordGot(a)
    if ns.Gesture and ns.Gesture.Arrive then ns.Gesture.Arrive(a.from, a.why, a.back, a.tier, a.kind, a.detail) end
end

-- anything held back by a fight: mugs that came in it, or cards still queued
local function Waiting()
    local q = ns.Gesture and ns.Gesture.arriveQueue
    return #arriveQ > 0 or (q and #q > 0) or false
end

function M.FlushArrive()
    PruneArriveQ()
    if ns.Gesture and ns.Gesture.Next then ns.Gesture.Next() end   -- a card the fight held back
    if #arriveQ == 0 then
        if ns.Gesture and ns.Gesture.CounterRefresh then pcall(ns.Gesture.CounterRefresh) end
        return
    end
    local items = arriveQ
    arriveQ = {}
    local groups, byKey = {}, {}
    for _, a in ipairs(items) do
        RecordGot(a)
        local gk = (a.kind or "") .. "\031" .. (a.detail or "") .. "\031" .. (a.back and "1" or "0")
        local grp = byKey[gk]
        if not grp then
            grp = { kind = a.kind, detail = a.detail, back = a.back and true or false, why = a.why, tier = a.tier or 1, entries = {} }
            byKey[gk] = grp
            groups[#groups + 1] = grp
        end
        grp.tier = math.max(grp.tier, a.tier or 1)
        grp.entries[#grp.entries + 1] = a
    end
    local G = ns.Gesture
    if G and G.ArriveBatch then
        for _, grp in ipairs(groups) do G.ArriveBatch(grp) end
    elseif G and G.Arrive then
        for _, a in ipairs(items) do G.Arrive(a.from, a.why, a.back, a.tier, a.kind, a.detail) end
    end
    if G and G.CounterRefresh then pcall(G.CounterRefresh) end
end

-- A mug back (3.10.2, Joe 03:31Z Dec 20: "I just /toast someone but I didn't
-- get a message for a raise back"). It comes two ways: Warpath's whisper
-- (M|r with back 1) and the emote itself ("Rowena raises a drink to you.
-- Cheers!"), which is all you get from someone who typed /drink back on an
-- older Warpath, or who has no Warpath. Whichever comes first shows
-- "Cheers! One back from <name>"; the other is dropped.
M.BACK_WAIT, M.BACK_DUP = 120, 30
M.BACK_WORDS = { "drink", "toast" }
-- Every mug plays that emote, so it may belong to a mug on its way (you both
-- raised one for the same run): the emote waits DRINK_WAIT for the whisper,
-- and within DRINK_SAME of it they're one mug.
M.DRINK_WAIT, M.DRINK_SAME = 2, 10
local drinkDue = {}   -- key -> the emote waiting for its whisper
function M.BackOnce(name)
    local k = Key(name)
    local at = session.backAt[k]
    if at and GetTime() - at < M.BACK_DUP then return false end
    session.backAt[k], session.gave[k] = GetTime(), nil
    return true
end
function M.OnEmote(text, sender)
    text, sender = Str(text), Str(sender)
    if not (text and sender and store) or IsMe(sender) then return end
    local resolved, rCls = ResolveName(sender)
    local full = Show(resolved or sender)
    if IsMe(full) then return end
    local k = Key(full)
    local g = session.gave[k]
    if not g or GetTime() - g.at > M.BACK_WAIT then return end
    local low = " " .. text:lower():gsub("[%p]", " ") .. " "
    if not low:find(" you ", 1, true) then return end   -- aimed at you
    local drink = false
    for _, w in ipairs(M.BACK_WORDS) do if low:find(w, 1, true) then drink = true break end end
    if not drink or drinkDue[k] then return end
    local mug = session.mugAt[k]
    if mug and GetTime() - mug < M.DRINK_SAME then return end   -- that mug's own emote
    local due = {}
    drinkDue[k] = due
    C_Timer.After(M.DRINK_WAIT, function()
        if drinkDue[k] ~= due then return end   -- the whisper came
        drinkDue[k] = nil
        if not store or not M.BackOnce(full) then return end
        session.drinkAt[k] = GetTime()
        local u = InGroup(full)
        local a = { from = { name = Show((u and u.name) or full), class = (u and u.class) or rCls }, why = T.toast.why,
            back = true, tier = g.tier, kind = "toast", detail = "" }
        if InCombat() then EnqueueArrive(a) return end
        Land(a)
    end)
end

-- Lightweight group presence ping (1|M|p|<ver>, reply 1|M|P|<ver>) so
-- Warpath 3.10.3+ party/raid members outside your guild/allies are discovered.
M.PING_GAP, M.PING_RENEW = 60, 300
local pingAt, pingReplyAt, pingSig = -1e9, -1e9, nil
function M.PingGroup(force)
    if not store or (cfg and cfg.mugOn == false) then return false end
    local ch = GroupChannel()
    if not ch then pingSig = nil return false end
    local W = ns.Wire
    if not (W and W.Send) then return false end
    local units = Units()
    if #units == 0 then return false end
    local keys, need = {}, false
    for _, p in ipairs(units) do
        keys[#keys + 1] = p.key
        if not M.HasWarpath(p.name) then need = true end
    end
    table.sort(keys)
    local sig = table.concat(keys, ",")
    local now = GetTime()
    if not force then
        if not need then pingSig = sig return false end
        if sig == pingSig and now - pingAt < M.PING_RENEW then return false end
        if now - pingAt < M.PING_GAP then return false end
    end
    pingAt, pingSig = now, sig
    return W.Send(C.PROTO .. "|M|p|" .. Clean(ns.VERSION or "", 20), ch, nil, W.NORMAL, nil, "MN")
end

-- what came in: text without "1|" ("M|..."), sender "First Last" or
-- "First-Last", channel WHISPER / PARTY / RAID / INSTANCE_CHAT / GUILD / ALLY
local heard = {}
local rosterHeld = {}   -- mug whispers waiting for the guild roster to load (cap 20, 30 s TTL)
M.ROSTER_HOLD_MAX, M.ROSTER_HOLD_TTL = 20, 30

function M.OnRoster()
    if #rosterHeld == 0 then return end
    local list = rosterHeld
    rosterHeld = {}
    local now = GetTime()
    for _, h in ipairs(list) do
        if now - h.at <= M.ROSTER_HOLD_TTL then
            pcall(M.OnMessage, h.text, h.sender, h.channel, true)
        end
    end
end

local TRUSTED_CH = { ALLY = true, GUILD = true, PARTY = true, RAID = true, INSTANCE_CHAT = true }
function M.OnMessage(text, sender, channel, replayed)
    if type(text) ~= "string" or #text > 200 or not Str(sender) or IsMe(sender) then return end
    local ally = channel == "ALLY"
    if not TRUSTED_CH[channel] then
        local with = session.withYou[Key(ResolveName(sender) or sender)]   -- the group often breaks up before the mug for its run
        if not Companion(sender) and not (channel == "WHISPER" and with and GetTime() - with < M.LATELY) then
            if channel == "WHISPER" and not replayed and ns.Roster and not ns.Roster.loaded and Get(IsInGuild) then
                if #rosterHeld < M.ROSTER_HOLD_MAX then
                    rosterHeld[#rosterHeld + 1] = { text = text, sender = sender, channel = channel, at = GetTime() }
                end
                if ns.Roster.Ask then ns.Roster.Ask() end
                return
            end
            if channel == "WHISPER" and ns.Roster and ns.Roster.Ask and Get(IsInGuild) then ns.Roster.Ask() end
            M.dropped = (M.dropped or 0) + 1
            return
        end
    end
    local op, rest = text:match("^M|([rnpPg])|(.*)$")
    if op == "p" or op == "P" then
        if channel ~= "PARTY" and channel ~= "RAID" and channel ~= "INSTANCE_CHAT" and channel ~= "WHISPER" then return end
        local ver = rest:match("^([%w%.%-]*)$")
        if not ver or #ver > 20 then M.dropped = (M.dropped or 0) + 1 return end
        M.Heard(sender, ver ~= "" and ver or nil)
        if op == "p" then
            local now = GetTime()
            local ch = GroupChannel()
            if ch and now - pingReplyAt >= M.PING_GAP and now - pingAt >= M.PING_GAP then
                pingReplyAt = now
                local function Reply()
                    local gch = GroupChannel()
                    if gch and ns.Wire and ns.Wire.Send then
                        ns.Wire.Send(C.PROTO .. "|M|P|" .. Clean(ns.VERSION or "", 20), gch, nil, ns.Wire.NORMAL, nil, "MN")
                    end
                end
                if C_Timer and C_Timer.After then C_Timer.After(1 + math.random() * 2, Reply) else Reply() end
            end
        end
        return
    end
    if op == "g" then
        if channel ~= "GUILD" then OnRound(sender, rest, channel) end
        return
    end
    if op == "r" then
        if channel ~= "WHISPER" and not ally then return end
        local tier, back, kind, detail, class = rest:match("^([123])|([01])|([%w:]*)|([^|]*)|(%u*)$")
        if not tier then M.dropped = (M.dropped or 0) + 1 return end
        M.Heard(sender)
        local rName, rCls = ResolveName(sender)
        local full = Show(rName or sender)
        local u = InGroup(full)
        local from = { name = full, class = (class ~= "" and class) or (u and u.class) or rCls or nil }
        -- the reason, said from your side ("for reaching 60")
        local _, _, why = M.Words(kind, detail)
        local a = { from = from, why = why or T.toast.why, back = back == "1", tier = tonumber(tier), kind = kind, detail = detail }
        local sk = Key(full)
        drinkDue[sk] = nil
        if a.back then
            local now, shown = GetTime(), session.drinkAt[sk]
            if shown and now - shown < M.BACK_DUP then session.drinkAt[sk] = nil return end   -- its emote already showed it
            local bk = sk .. "|" .. a.kind .. "|" .. a.detail   -- one for each mug you raised, not one for all of them
            if session.backs[bk] and now - session.backs[bk] < M.BACK_DUP then return end
            session.backs[bk], session.backAt[sk], session.gave[sk] = now, now, nil
        else
            local now = GetTime()
            session.mugAt[sk] = now
            local drank = session.drinkAt[sk]
            if drank and now - drank < M.DRINK_SAME then session.drinkAt[sk] = nil return end   -- its emote already showed it
            if a.kind == "toast" or a.kind == "" then
                if session.inManual[sk] and now - session.inManual[sk] < M.IN_MANUAL_CD then
                    M.spam = (M.spam or 0) + 1
                    return
                end
                session.inManual[sk] = now
            else
                local mk = sk .. "|" .. a.kind .. "|" .. a.detail
                if session.inMoment[mk] and now - session.inMoment[mk] < M.IN_MOMENT_CD then
                    M.spam = (M.spam or 0) + 1
                    return
                end
                session.inMoment[mk] = now
            end
        end
        if OneRound(a, full) then return end
        if InCombat() then EnqueueArrive(a) return end
        Land(a)
    elseif op == "n" then
        local kind, detail, class, map, x, y = rest:match("^([%w:]+)|([^|]*)|(%u*)|(%d+)|([%d.]*)|([%d.]*)$")
        if not kind then M.dropped = (M.dropped or 0) + 1 return end
        M.Heard(sender)
        -- the same note on GUILD and PARTY: once
        local now = GetTime()
        local hk = Key(sender) .. "|" .. kind .. "|" .. detail
        if heard[hk] and now - heard[hk] < 60 then return end
        heard[hk] = now
        -- sweep stale heard keys periodically
        local hn = 0
        for _ in pairs(heard) do hn = hn + 1 end
        if hn > 100 then
            for k2, t2 in pairs(heard) do if now - t2 >= 60 then heard[k2] = nil end end
        end
        -- reach (Joe 04:35Z Dec 19): firsts, rungs and big levels reach
        -- everyone at any distance; only a plain level-up needs your group
        -- or 40 yards
        local who = { name = Show(sender), class = class ~= "" and class or nil }
        if kind == "lvl" then
            local lv = tonumber(detail)
            local big = lv and (M.LEVELS[lv] or (who.class and M.CLASS[who.class] and M.CLASS[who.class][lv]))
            if not (big or InGroup(sender) or Near(tonumber(map), tonumber(x), tonumber(y))) then return end
        end
        if kind == "do:welcome" or kind == "do:joined" then
            -- guild, group and allies (Joe 06:47Z); one offer per account; WELCOME_DAY a day
            if not store then return end
            if WelcomeSeen(detail, sender) then return end
            local today = date("%Y-%m-%d")
            if store.n.welK ~= today then store.n.welK, store.n.welN = today, 0 end
            if (store.n.welN or 0) >= M.WELCOME_DAY then return end
        end
        if kind == "lvl" then
            M.Level(who, tonumber(detail), true)
        elseif M.GONE[kind] then return
        elseif kind == "first" or kind:match("^rung:%w+$") or kind:match("^do:%w+$") then
            M.Moment(kind, who, detail)
        end
    end
end

---------------------------------------------------------------------------
-- Moments: a companion's level (UNIT_LEVEL on the group, or their note)
---------------------------------------------------------------------------
-- told: their own note says they just reached it. Without one (UNIT_LEVEL
-- on your group), a level counts only if you saw them at a lower one THIS
-- session: joining a raid of 60s, or a groupmate logging in at 60, is not
-- news (Joe's reports 22:50Z and 22:54Z Dec 19).
function M.Level(who, level, told)
    if not (store and who and level and level >= 10) then return end
    local k = Key(who.name)
    local sawNow = session.lv[k]
    session.lv[k] = math.max(sawNow or 0, level)
    -- once per companion per level; but a level first seen as they reached it
    -- (UNIT_LEVEL beats their note) is still news when the note says so
    if (store.lv[k] or 0) >= level and not (told and session.unsaid[k] == level) then return end
    store.lv[k] = level
    if not told and not (sawNow and sawNow < level) then session.unsaid[k] = level return end
    session.unsaid[k] = nil
    local cl = who.class and M.CLASS[who.class] and M.CLASS[who.class][level]
    local kind = cl and "class" or M.LEVELS[level] and "mile" or "lvl"
    if kind == "lvl" and level % M.LEVEL_EVERY ~= 0 then return end
    M.Moment(kind, who, Detail(level))
end

---------------------------------------------------------------------------
-- Your own firsts and rungs: noticed here, told to companions (M.Tell)
---------------------------------------------------------------------------
local function First(what, subject)
    if not store then return end
    local k = subject and (what .. ":" .. subject) or what
    if store.firsts[k] then return end
    store.firsts[k] = time()
    if store.base then M.Tell("first", subject and (Clean(what) .. "~" .. subject) or Clean(what)) end
end
M.First = First

-- Next version: a ladder remembers the highest step reached by its value
-- (db.mugs.reach), so retuned steps (creatures, gold) and new ladders work.
-- A ladder never measured before starts quietly where you are (no old news
-- after the update); 3.10's db.mugs.rungs is left as it was.
local function Rungs(ladder, n, quiet)
    local L = M.LADDERS[ladder]
    if not (store and L and type(n) == "number") then return end
    local top = 0
    for i = 1, Steps(L) do if n >= L[i] then top = L[i] end end
    local rk = L.reach or ladder   -- a retuned ladder may keep its reach under a new name
    local had = store.reach[rk]
    if had == nil or quiet then store.reach[rk] = math.max(had or 0, top) return end
    if top > had then
        store.reach[rk] = top
        M.Tell("rung:" .. ladder, Detail(top))
    end
end
M.Rungs = Rungs

---------------------------------------------------------------------------
-- The scan: what other modules count, read every few seconds
---------------------------------------------------------------------------
local seen      -- the counts at the last scan (memory only)
local groupT = {}   -- key -> grouped seconds this session
local metToday = {} -- key -> true: joined you this session
local lastSeen = {} -- key -> when you were last together (before this session)
local hks = {}      -- GetTime() of each honourable kill while grouped

local function Totals()
    local t = ns.Life and ns.Life.Totals and ns.Life.Totals()
    if not t then return nil end
    local key = ns.myFull or ns.myName
    local gdb = ns.gdb
    local R = key and gdb and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    t.mates = type(R) == "table" and type(R.mates) == "table" and R.mates or {}
    local B = key and gdb and type(gdb.bgChars) == "table" and gdb.bgChars[key]
    t.matchList = type(B) == "table" and type(B.matches) == "table" and B.matches or {}
    t.wins = 0
    for _, x in pairs(t.bg) do t.wins = t.wins + (x.w or 0) end
    t.settled = 0
    for _, n in pairs(t.kos) do t.settled = t.settled + (n or 0) end
    t.money = Num(Get(GetMoney)) or 0
    return t
end

-- The companion a group moment goes to: only Warpath 3.10+ peers are
-- eligible (so a non-Warpath party member can't crowd out a Warpath friend).
-- Prefers allies, then guildmates, then time spent together; passes over
-- anyone asked within 10 minutes.
local function Best(names)
    local best, bs
    for _, p in ipairs(names) do
        local raw = Str(p.full) or Str(p.name)
        if raw then
            local rName, rCls = ResolveName(raw)
            local full = Show(rName or raw)
            if Str(full) and not IsMe(full) and M.HasWarpath(full) then
                local s = (Ally(full) and 3e9 or 0) + (Guildmate(full) and 1e9 or 0)
                local mate = ns.Life and ns.Life.Mate and (ns.Life.Mate(full) or ns.Life.Mate(M.FirstName(full)))
                s = s + (mate and mate.s or 0)
                local t = session.pair[Key(full)]
                if t and GetTime() - t < M.PAIR_GAP then s = s - 1e10 end
                if not bs or s > bs then
                    best, bs = { name = full, class = Str(p.class) or rCls }, s
                end
            end
        end
    end
    return best
end

-- Everyone of them with Warpath: a run or a win is shared by all.
local function Everyone(names)
    local out, had = {}, {}
    for _, p in ipairs(names) do
        local who = Best({ p })
        local k = who and Key(who.name)
        if k and not had[k] then had[k] = true out[#out + 1] = who end
    end
    return out
end

local function Item(link)
    return Str(link) and (link:match("%[(.-)%]") or link) or nil
end

local function IsEquippable(link)
    if not Str(link) or not link:find("item:%d+") then return true end
    local _, _, _, _, _, classID = ItemInstant(link)
    if not classID then return true end
    return classID == 2 or classID == 4   -- weapon or armor (skip crafting mats/patterns/quest items)
end

local function NewRun(id, d, e, t)
    local party = type(e.party) == "table" and e.party or {}
    -- in a raid the run's party is only your own subgroup
    local all = Everyone(party)
    if Get(IsInRaid) then
        local more = {}
        for _, p in ipairs(party) do more[#more + 1] = p end
        for _, p in ipairs(Units()) do more[#more + 1] = p end
        all = Everyone(more)
    end
    local name = d.name or "the dungeon"
    -- Only a run worth one (Joe, Dec 28, on "no deaths": "this is gonna happen
    -- too often"; 37 of his 64 runs had none, and every run offered a mug).
    -- A raid night always has wipes: do:wipes3 is its moment.
    local raid = M.RAIDS[id]
    local note = e.clear and (d.runs == 1 and ("first time through " .. name)
        or not raid and (e.wipes or 0) > 0 and "came back from a wipe") or nil
    if note then
        for _, who in ipairs(all) do M.Moment("run", who, Detail(name, note)) end
    end
    -- an equippable epic won on Need by a companion (skip Greed / crafting mats);
    -- not in a raid, where every boss drops them (22 in one of Joe's nights)
    for _, drop in ipairs(not raid and type(e.drops) == "table" and e.drops or {}) do
        if (drop.q or 0) >= 4 and Str(drop.winner) and not IsMe(drop.winner)
            and (drop.wkind == nil or drop.wkind == "need") and IsEquippable(drop.item) then
            local rName, rCls = ResolveName(drop.winner)
            M.Moment("loot", { name = Show(rName or drop.winner), class = Str(drop.wclass) or rCls }, Detail(Item(drop.item)))
        end
    end
    -- runs together: the pair ladder (Deeds counts a run with a boss)
    for _, p in ipairs(party) do
        local m = t.mates[p.name]
        local was = seen and seen.mates[p.name]
        local n, n0 = m and m.n or 0, was or 0
        local rName, rCls = ResolveName(p.full or p.name)
        for i = 1, 3 do
            local mark = M.LADDERS.pruns[i]
            if n0 < mark and n >= mark then
                M.Moment("rung:pruns", { name = Show(rName or p.full or p.name), class = Str(p.class) or rCls }, Detail(mark))
            end
        end
    end
end

local function Scan()
    if not store then return end
    local ok, t = pcall(Totals)
    if not ok or not t then return end
    local mates = {}
    for name, m in pairs(t.mates) do mates[name] = type(m) == "table" and m.n or 0 end
    t.matesN = mates
    if not seen then
        -- the first look: today's counts are the floor (no flood of old news)
        local quiet = not store.base
        pcall(M.Mine, t, true)
        Rungs("mobs", t.mobs, quiet) Rungs("hk", t.kills, quiet) Rungs("runs", t.runs, quiet)
        Rungs("bgwins", t.wins, quiet) Rungs("grudges", t.settled, quiet) Rungs("gold", math.floor(t.gold / 10000), quiet)
        if not store.base then
            if t.kills > 0 then store.firsts.hk = 0 end
            if t.runs > 0 then store.firsts.dg = 0 end
            if t.wins > 0 then store.firsts.bgwin = 0 end
            if t.settled > 0 then store.firsts.grudge = 0 end
            if t.money >= 1000000 then store.firsts.gold = 0 end
            local life = ns.db and ns.db.life
            if type(life) == "table" and type(life.odd) == "table" and life.odd.mount1 then store.firsts.ride = 0 end
            for map in pairs(type(life) == "table" and type(life.cities) == "table" and life.cities or {}) do
                local info = Get(C_Map.GetMapInfo, map)
                if info and Str(info.name) then store.firsts["city:" .. info.name] = 0 end
            end
            local lv = Num(Get(UnitLevel, "player")) or 1
            if lv >= 20 then store.firsts.flight, store.firsts.ah = 0, 0 end   -- an old hand has flown and sold
            if lv >= 50 then store.firsts.epic = 0 end
            store.base = time()
        end
        seen = { mates = mates, dg = {}, matches = #t.matchList, matchTotal = t.matches or 0, matchLast = t.matchList[#t.matchList], kos = {}, kills = t.kills,
            camp = ns.db and ns.db.campaign or nil }
        for id, d in pairs(t.dg) do seen.dg[id] = d.runs end
        for n, v in pairs(t.kos) do seen.kos[n] = v end
        return
    end
    -- own rungs and firsts
    pcall(M.Mine, t)
    Rungs("mobs", t.mobs) Rungs("hk", t.kills) Rungs("runs", t.runs)
    Rungs("bgwins", t.wins) Rungs("grudges", t.settled) Rungs("gold", math.floor(t.gold / 10000))
    if t.kills > 0 then First("hk") end
    if t.runs > 0 then First("dg") end
    if t.wins > 0 then First("bgwin") end
    if t.settled > 0 then First("grudge") end
    if t.money >= 1000000 then First("gold") end
    -- runs that just closed
    for id, d in pairs(t.dg) do
        local was = seen.dg[id] or 0
        if d.runs > was and d.log and #d.log > 0 then
            pcall(NewRun, id, d, d.log[#d.log], t)
            pcall(M.MyRun, id, d, d.log[#d.log])
        end
        seen.dg[id] = d.runs
    end
    seen.mates = mates
    -- battlegrounds won together
    local matchLast = t.matchList[#t.matchList]
    local matchTotal = t.matches or 0
    if #t.matchList > seen.matches or matchTotal > (seen.matchTotal or 0) or (matchLast and matchLast ~= seen.matchLast) then
        if type(matchLast) == "table" and matchLast.res == "won" then
            local team = {}
            for _, n in ipairs(type(matchLast.team) == "table" and matchLast.team or {}) do
                if Companion(n) then team[#team + 1] = { name = n, class = matchLast.teamC and matchLast.teamC[n] } end
            end
            local f = ns.Battle and ns.Battle.BY and ns.Battle.BY[matchLast.bg]
            local all, today = Everyone(team), M.Day()
            if #all > 0 and store.n.bgDay ~= today then   -- the day's first win with a friend, not each one
                store.n.bgDay = today
                for _, who in ipairs(all) do M.Moment("bg", who, Detail(f and f.name or "the battleground")) end
            end
        end
    end
    seen.matches, seen.matchTotal, seen.matchLast = #t.matchList, matchTotal, matchLast
    -- grudges settled with a companion at your side
    for name, n in pairs(t.kos) do
        if n > (seen.kos[name] or 0) then
            local who = Best(Units())
            if who then M.Moment("grudge", who, Detail(Show(name))) end
        end
        seen.kos[name] = n
    end
    -- honourable kills beside a companion (3 within 5 minutes)
    local now = GetTime()
    if t.kills > seen.kills and Get(IsInGroup) and not S.inInstance then
        for _ = 1, t.kills - seen.kills do hks[#hks + 1] = now end
    end
    seen.kills = t.kills
    while hks[1] and now - hks[1] > M.FOUGHT_SECS do table.remove(hks, 1) end
    if #hks >= M.FOUGHT then
        hks = {}
        local who = Best(Units())
        if who then M.Moment("fought", who) end
    end
    -- a Ledger record beaten tonight, with them (once a campaign each)
    pcall(M.Records, t)
    -- allies newly accepted
    pcall(M.NewAllies)
end
M.Scan = Scan

function M.ScanSoon()
    if scanDue or not (C_Timer and C_Timer.After) then return end
    scanDue = true
    C_Timer.After(0.2, function()
        scanDue = nil
        if store then Held(Scan) end
    end)
end

-- Records: the open campaign passing every closed one's kills (bloodiest)
-- or yards (farthest), once per campaign, with a companion in your group.
function M.Records()
    -- next version: only once there are RECORD_AFTER closed campaigns, and
    -- only by RECORD_BY over the old best (early records fell every night).
    -- With a companion in your group it's a moment together; either way your
    -- companions hear of it ("do:record").
    local c = ns.db and ns.db.campaign
    if type(c) ~= "table" then return end
    local closed = type(ns.db.campaigns) == "table" and ns.db.campaigns or {}
    if #closed < M.RECORD_AFTER then return end
    c.mugRec = type(c.mugRec) == "table" and c.mugRec or {}
    local best = { kills = 0, yards = 0 }
    for _, old in ipairs(closed) do
        for k in pairs(best) do best[k] = math.max(best[k], old[k] or 0) end
    end
    local sess = ns.session or {}
    local words = { kills = { "Bloodiest night", "bloodiest night" }, yards = { "Farthest night", "farthest night" } }
    for k, w in pairs(words) do
        if not c.mugRec[k] and best[k] > 0 and (sess[k] or 0) > best[k] * M.RECORD_BY then
            c.mugRec[k] = true
            local who = Get(IsInGroup) and Best(Units())
            if who then M.Moment("record", who, Detail(w[1], w[2])) end
            M.Did("record", w[1])
        end
    end
end

local allySeen
function M.NewAllies()
    local A = ns.Allies
    if not (A and A.List) then return end
    local now = {}
    for _, p in ipairs(A.List()) do
        if p.st == "ok" then now[p.main or ""] = p end
    end
    if allySeen then
        for main, p in pairs(now) do
            if not allySeen[main] then
                local c = p.chars and p.chars[main]
                local name = c and c.n
                if not Str(name) and type(p.chars) == "table" then
                    for _, x in pairs(p.chars) do if Str(x.n) then name, c = x.n, x break end end
                end
                if Str(name) then M.Moment("ally", { name = Show(name), class = c and c.k }) end
            end
        end
    end
    allySeen = now
end

-- Each second while grouped: time together tonight, the hours ladder,
-- reunions and anniversaries for who's just joined.
local function Together(dt)
    if not store then return end
    local list = Units()
    local here = {}
    for _, p in ipairs(list) do
        here[p.key] = true
        session.withYou[p.key] = GetTime()
        groupT[p.key] = (groupT[p.key] or 0) + dt
        if groupT[p.key] >= M.TONIGHT and groupT[p.key] - dt < M.TONIGHT then M.Moment("tonight", p) end
        -- hours on the road together (Life counts them)
        local mate = ns.Life and ns.Life.Mate and (ns.Life.Mate(p.name) or ns.Life.Mate(p.short))
        if mate and M.HasWarpath(p.name) then
            local pr = M.Pair(p.name, p.class, true)
            if pr then
                local h = math.floor((mate.s or 0) / 3600)
                local had = pr.h or h
                for i = 1, 3 do
                    local mark = M.LADDERS.phours[i]
                    if had < mark and h >= mark then M.Moment("rung:phours", p, Detail(mark)) end
                end
                pr.h = h
            end
        end
        -- someone you haven't met in a while isn't known to run Warpath until
        -- they answer the ping
        if not metToday[p.key] and (M.HasWarpath(p.name) or groupT[p.key] >= M.JOIN_WAIT) then
            metToday[p.key] = true
            M.Joined(p, mate)
        end
    end
end

-- The day you play: it turns at 6 in the morning, not in the middle of a night.
function M.Day() return date("%Y-%m-%d", time() - 6 * 3600) end

-- "X joins you" once a day per person, on any of your characters (Joe, Dec 28:
-- "this should surely only pop once a day or something"). metToday starts over
-- at a /reload, a login and a swap to another character; this doesn't.
local function GreetedToday()
    local g = ns.gdb
    if type(g) ~= "table" then return {} end
    local met, day = g.mugMet, M.Day()
    if type(met) ~= "table" or met.day ~= day or type(met.who) ~= "table" then
        met = { day = day, who = {} }
        g.mugMet = met
    end
    return met.who
end

function M.Joined(p, mate)
    if not M.HasWarpath(p.name) then return end
    local now = time()
    local last = lastSeen[p.key]   -- from before this session (Life moves mate.l on as you play)
    local first = mate and mate.f ~= 0 and mate.f or nil
    local pr = M.Pair(p.name, p.class, true)
    local greeted, k = GreetedToday(), Key(ResolveName(p.name) or p.name)
    local function Greet(kind, detail)
        greeted[k] = true
        M.Moment(kind, p, detail)
    end
    -- a year (or a month) since you met, once each
    if first and pr then
        local days = (now - first) / 86400
        if days >= 365 and not pr.y then
            pr.y = now
            Greet("anniv", Detail("One year", "a year"))
        elseif days >= 30 and days < 60 and not pr.mo then
            pr.mo = now
            Greet("anniv", Detail("A month", "a month"))
        end
    end
    if last and now - last >= M.REUNION then
        local weeks = math.floor((now - last) / (7 * 86400))
        Greet("reunion", Detail(weeks >= 2 and (weeks .. " weeks") or "two weeks"))
    elseif not greeted[k] and (Ally(p.name) or (ns.Life and ns.Life.Mate and (M.RegularRuns(p.name) >= 2))) then
        Greet("join")
    end
end

function M.RegularRuns(name)
    local key = ns.myFull or ns.myName
    local gdb = ns.gdb
    local R = key and gdb and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    local mates = type(R) == "table" and type(R.mates) == "table" and R.mates
    if not mates then return 0 end
    local m = mates[name]
    if type(m) == "table" then return m.n or 0 end
    -- Deeds keys R.mates by UnitName (first name only on Forever), while M.Units uses full names
    local want, wantFirst = Key(name), FirstKey(name)
    if want == "" then return 0 end
    local best = 0
    for k, e in pairs(mates) do
        if type(e) == "table" and (Key(k) == want or (not k:find("[%s%-]") and FirstKey(k) == wantFirst)) then
            best = math.max(best, e.n or 0)
        end
    end
    return best
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------
local function Pattern(fmt)
    if not Str(fmt) then return nil end
    -- mark the slots first: escaping turned "%1$s" into "%%1%$s", which the
    -- old slot match missed (3.10.1: duel lines never matched)
    local s = fmt:gsub("%%%d?%$?([sd])", "\001%1")
    s = s:gsub("([%(%)%.%%%+%-%*%?%[%]%^%$])", "%%%1")
    s = s:gsub("\001s", "(.+)"):gsub("\001d", "(%%d+)")
    return "^" .. s .. "$"
end
M.Pattern = Pattern

local PAT = {}
local function Pat(name, default)
    if PAT[name] == nil then PAT[name] = Pattern(_G[name] or default) or false end
    return PAT[name] or nil
end

local rez        -- { who, at }: the last resurrect offered to you
local fell       -- { who, at }: you and a companion both died in one fight
local function DuelLine(text)
    local p = Pat("DUEL_WINNER_KNOCKOUT", "%1$s has defeated %2$s in a duel")
    -- 3.10.1: "p and text:match(p)" kept only the first capture (b was
    -- always nil), so no duel moment could fire
    local a, b
    if p and Str(text) then a, b = text:match(p) end
    if not a then
        p = Pat("DUEL_WINNER_RETREAT", "%2$s has fled from %1$s in a duel")
        local x, y
        if p and Str(text) then x, y = text:match(p) end
        a, b = y, x
    end
    if not (a and b) then return end
    -- next version: ten duels won in a row (a loss starts again)
    if store and IsMe(a) then
        store.n.duels = (store.n.duels or 0) + 1
        if store.n.duels == 10 then M.Did("duels") end
    elseif store and IsMe(b) then
        store.n.duels = 0
    end
    local other = IsMe(a) and b or IsMe(b) and a or nil
    if other and Companion(other) then
        local rName, rCls = ResolveName(other)
        local full = Show(rName or other)
        local u = InGroup(full)
        M.Moment("duel", { name = full, class = (u and u.class) or rCls })
    end
end

local function System(text)
    text = Str(text)
    if not text then return end
    DuelLine(text)
    local p = Pat("ERR_GUILD_JOIN_S", "%s has joined the guild.")
    local who = p and text:match(p)
    if who and not IsMe(who) then
        local rName, rCls = ResolveName(who)
        M.Moment("guild", { name = Show(rName or who), class = rCls })
    end
    p = Pat("ERR_AUCTION_SOLD_S", "A buyer has been found for your auction of %s.")
    if p and text:match(p) then First("ah") end
end

M.SK_MAX = 60   -- skills kept per character (a character has about 20)
local function Skill(text)
    local p = Pat("SKILL_RANK_UP", "Your skill in %s has increased to %d.")
    -- (3.10.1: "p and text:match(p)" kept only the first capture, so n was
    -- always nil and no skill moment could ever fire)
    local skill, n
    if p and Str(text) then skill, n = text:match(p) end
    n = tonumber(n)
    -- 3.10.1: Forever has no GetNumSkillLines/GetSkillLineInfo, so this line
    -- is the only way to know a skill. Kept from the update on (no history).
    if skill and n and store and type(store.sk) == "table" then
        local known = store.sk[skill] ~= nil
        local count = 0
        if not known then for _ in pairs(store.sk) do count = count + 1 end end
        if (known or count < M.SK_MAX) and n > (store.sk[skill] or 0) then store.sk[skill] = n end
    end
    if skill and (n == 150 or n == 225 or n == 300) then First("skill", Detail(skill, n)) end
end

local function Faction(text)
    local p = Pat("FACTION_STANDING_CHANGED", "You are now %s with %s.")
    local standing, faction   -- both captures (3.10.1: "and" kept only the first)
    if p and Str(text) then standing, faction = text:match(p) end
    local exalted = _G.FACTION_STANDING_LABEL8 or "Exalted"
    if standing == exalted and faction then First("exalted", Clean(faction)) end
end

---------------------------------------------------------------------------
-- Next version: your own moments (M.DEEDS), told as "do:<key>" notes.
-- Data is read from what Warpath already keeps (Life, Deeds, Battle, Queue,
-- Record, Grudge); the few new counters live in db.mugs.n. Every threshold
-- read from a total starts quietly at the update (store.v2): a player
-- already past it isn't told old news.
---------------------------------------------------------------------------
local X = { quiet = false, snap = nil, acts = nil, actN = -1 }
M.X = X

-- tell companions of a deed of yours
local function Did(key, sub, n)
    local d = M.DEEDS[key]
    if not (store and d) or X.quiet then return end
    M.Tell("do:" .. key, Detail(sub or "", n))
end
M.Did = Did

-- once ever (per subject): marked even while quiet
local function Once(key, sub, n)
    if not store then return end
    local k = "do:" .. key .. (sub and (":" .. sub) or "")
    if store.firsts[k] then return end
    store.firsts[k] = time()
    Did(key, sub, n)
end
M.Once = Once

-- once a calendar month
local function Monthly(key, sub, n)
    if not store then return end
    local mo = date("%Y-%m")
    if store.mo[key] == mo then return end
    store.mo[key] = mo
    Did(key, sub, n)
end

-- a count that matters each time it grows (days played, days in the air)
local function Grew(key, n)
    local had = store.reach[key]
    if had == nil or X.quiet then store.reach[key] = math.max(had or 0, n) return false end
    if n > had then store.reach[key] = n return true end
    return false
end

local function Count(key, by)
    store.n[key] = (store.n[key] or 0) + (by or 1)
    return store.n[key]
end

-- Seconds by activity over the life rows (Life.lua: one activity per
-- second since the recorder began, 3.10). Closed rows are summed once.
local function Acts()
    local life = ns.db and ns.db.life
    local rows = type(life) == "table" and type(life.rows) == "table" and life.rows or {}
    local open = type(rows[#rows]) == "table" and rows[#rows] or nil
    local closed = open and #rows - 1 or #rows
    if X.actN ~= closed and ns.Life and ns.Life.UnpackRow then
        local sum = { dead = 0, air = 0, idle = 0, town = 0 }
        for i = 1, closed do
            local ok, r = pcall(ns.Life.UnpackRow, rows[i])
            if ok and type(r) == "table" then for k in pairs(sum) do sum[k] = sum[k] + (r[k] or 0) end end
        end
        X.acts, X.actN = sum, closed
    end
    local out = {}
    for k, v in pairs(X.acts or { dead = 0, air = 0, idle = 0, town = 0 }) do out[k] = v + (open and Num(open[k]) or 0) end
    local odd = type(life) == "table" and type(life.odd) == "table" and life.odd or {}
    out.town = out.town + (Num(odd.townIdle) or 0)   -- idle while resting is "idle", but it's still town
    return out
end
M.Acts = Acts

-- Different quests: the client's list of completed quest IDs where it has
-- one (probe), else the turn-ins Deeds counted.
local function Quests(t)
    local api = C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs
    if type(api) == "function" then
        local ok, ids = pcall(api)
        if ok and type(ids) == "table" and #ids > 0 then return #ids end
    end
    if type(GetQuestsCompleted) == "function" then
        local ok, set = pcall(GetQuestsCompleted)
        if ok and type(set) == "table" then
            local n = 0
            for _ in pairs(set) do n = n + 1 end
            if n > 0 then return n end
        end
    end
    return t.quests or 0
end

-- Campaigns of 30 minutes or more, counted for good (Life keeps every
-- campaign's summary since 3.10; db.campaigns only the last 30).
M.CAMP_MIN = 1800
local function Camps30()
    local n = store.n
    local list = ns.db and type(ns.db.campaigns) == "table" and ns.db.campaigns or {}
    if n.campN == nil then
        local cnt, top = 0, 0
        local L = ns.Life
        local life = ns.db and ns.db.life
        local total = L and L.Count and type(life) == "table" and type(life.camps) == "table" and L.Count(life.camps) or 0
        for i = 1, total do
            local c = L.Camp(i)
            if c then
                if (c.played or 0) >= M.CAMP_MIN then cnt = cnt + 1 end
                top = math.max(top, c.start or 0)
            end
        end
        local since = top
        for _, c in ipairs(list) do
            if type(c) == "table" and type(c.start) == "number" and c.start > since then
                if (c.played or 0) >= M.CAMP_MIN then cnt = cnt + 1 end
                top = math.max(top, c.start)
            end
        end
        n.campN, n.campT = cnt, top
        return cnt
    end
    local since, top = n.campT or 0, n.campT or 0
    for _, c in ipairs(list) do
        if type(c) == "table" and type(c.start) == "number" and c.start > since then
            if (c.played or 0) >= M.CAMP_MIN then n.campN = n.campN + 1 end
            top = math.max(top, c.start)
        end
    end
    n.campT = top
    return n.campN
end

-- Every zone of each continent (capitals left out: the other side's are
-- out of reach). The world map's lists, ChronLedgerLands.lua.
M.ZONES = {
    { "Kalimdor", { 1411, 1412, 1413, 1438, 1439, 1440, 1441, 1442, 1443, 1444, 1445, 1446, 1447, 1448, 1449, 1450, 1451, 1452 } },
    { "the Eastern Kingdoms", { 1416, 1417, 1418, 1419, 1420, 1421, 1422, 1423, 1424, 1425, 1426, 1427, 1428, 1429, 1430,
        1431, 1432, 1433, 1434, 1435, 1436, 1437 } },
}
-- The 5-player dungeons with a known end (DungeonLore's own list)
M.DUNGEONS5 = { 389, 43, 36, 33, 48, 34, 90, 47, 189, 129, 70, 209, 349, 109, 230, 229, 429, 289, 329, 2959 }
-- Raids: Molten Core, Onyxia, Blackwing Lair, Zul'Gurub, both Ahn'Qirajs,
-- Naxxramas, Hyjal Summit, the Barrow Deeps
M.RAIDS = { [409] = true, [249] = true, [469] = true, [309] = true, [509] = true, [531] = true, [533] = true, [2981] = true, [3052] = true }
M.CAPITALS = { Horde = { [1453] = "Stormwind", [1455] = "Ironforge", [1457] = "Darnassus" },
    Alliance = { [1454] = "Orgrimmar", [1456] = "Thunder Bluff", [1458] = "the Undercity" } }
-- epic class mounts (Paladin Charger, Warlock Dreadsteed): a fast mount
-- even where Riding isn't 150 (Gemini, 05:29Z)
M.EPIC_MOUNTS = { 23214, 23161 }

-- The client's skill list where it has one; on Forever (no GetNumSkillLines,
-- Joe's probe 07:14Z Dec 19) only what the skill-up lines told db.mugs.sk.
local function Skills()
    local out = {}
    -- forever: no skill list there; CHAT_MSG_SKILL fills db.mugs.sk (merged below)
    local n = type(GetSkillLineInfo) == "function" and Num(Get(GetNumSkillLines)) or 0
    for i = 1, math.min(n, 80) do
        local ok, name, header, _, rank = pcall(GetSkillLineInfo, i)
        if ok and Str(name) and not header and Num(rank) then out[name] = rank end
    end
    for name, r in pairs(store and type(store.sk) == "table" and store.sk or {}) do
        if Str(name) and Num(r) and r > (out[name] or 0) then out[name] = r end
    end
    return out
end
M.Skills = Skills

-- Fast mount (3.10.1). Forever shows no Riding skill, so it's read from the
-- ride itself: mounted, not on a flight, outside instances, at epic speed
-- (100% = 14 yd/s) for FAST_SECS. It's told only if Warpath saw this
-- character on a slow mount first (60% = 11.2 yd/s, carrot and spurs
-- included); a first look already fast is marked quietly, as old news.
M.FAST_SPEED, M.SLOW_SPEED, M.FAST_SECS = 13.8, 9.5, 3
function M.FastMount()
    if not store or store.firsts["do:fastmount"] then return end
    if store.n.slow then
        store.n.ridingDay = date("%Y-%m-%d")   -- beats the big spend that bought it
        Once("fastmount")
    else
        store.firsts["do:fastmount"] = time()
    end
end
local function RideSpeed()
    if S.inInstance or not Get(IsMounted) or Get(UnitOnTaxi, "player") then return nil end
    local okI, inside = pcall(IsInInstance)
    if okI and inside == true then return nil end
    local cur, run = Get(GetUnitSpeed, "player")
    run, cur = Num(run), Num(cur)
    -- Use ground runSpeed (avoids falling/knockback spikes in currentSpeed)
    return (run and run > 0) and run or cur or 0
end
function M.Ride()
    if not store or store.firsts["do:fastmount"] then return end
    local v = RideSpeed()
    if v and v >= M.FAST_SPEED then
        X.fastN = (X.fastN or 0) + 1
        if X.fastN >= M.FAST_SECS then M.FastMount() end
        return
    end
    X.fastN = 0
    if v and v >= M.SLOW_SPEED then
        X.slowN = (X.slowN or 0) + 1
        if X.slowN >= M.FAST_SECS then store.n.slow = true end
    else
        X.slowN = 0
    end
end

local function SkillChecks()
    local sk = Skills()
    local riding = 0
    for name, r in pairs(sk) do
        if name:find("Riding") or name:find("Horsemanship") or name:find("Piloting") then riding = math.max(riding, r) end
    end
    local epic = riding >= 150
    for _, id in ipairs(M.EPIC_MOUNTS) do
        if not epic and type(IsSpellKnown) == "function" then
            local ok, known = pcall(IsSpellKnown, id)
            epic = ok and known == true
        end
    end
    if riding > (store.n.riding or 0) then
        if store.n.riding then store.n.ridingDay = date("%Y-%m-%d") end   -- riding trained today (beats a big spend)
        store.n.riding = riding
    end
    if epic then M.FastMount() end
    if (sk["Cooking"] or 0) >= 300 and (sk["First Aid"] or 0) >= 300 and (sk["Fishing"] or 0) >= 300 then Once("cff") end
    if (sk["Unarmed"] or 0) >= 300 then Once("unarmed") end
end

-- who killed you (Life.Died -> M.Died): counted here, for the nemesis
function M.KilledBy(name)
    if not (store and Str(name)) then return end
    local k = Key(name)
    store.n.kb = type(store.n.kb) == "table" and store.n.kb or {}
    store.n.kb[k] = (store.n.kb[k] or 0) + 1
    local n = 0
    for _ in pairs(store.n.kb) do n = n + 1 end
    if n > 50 then   -- keep the 50 who killed you most
        local worst, wn
        for k2, v in pairs(store.n.kb) do if k2 ~= k and (not wn or v < wn) then worst, wn = k2, v end end
        if worst then store.n.kb[worst] = nil end
    end
end
local function Nemesis()
    local best, bn
    for k, v in pairs(type(store.n.kb) == "table" and store.n.kb or {}) do
        if not bn or v > bn then best, bn = k, v end
    end
    return (bn or 0) >= 3 and best or nil
end

local function Born()
    local db0 = ns.db
    local t = db0 and type(db0.play) == "table" and Num(db0.play.base) or nil
    local function Older(v) if Num(v) and v > 0 and (not t or v < t) then t = v end end
    if ns.Life and ns.Life.ReadMark then local m = ns.Life.ReadMark(1) Older(m and m.t) end
    if ns.Life and ns.Life.Camp then local c = ns.Life.Camp(1) Older(c and c.start) end
    local list = db0 and type(db0.campaigns) == "table" and db0.campaigns or {}
    Older(type(list[#list]) == "table" and list[#list].start)
    Older(db0 and type(db0.deeds) == "table" and type(db0.deeds[1]) == "table" and db0.deeds[1].t)
    return t
end

local function Streak(list, res)
    local n = 0
    for i = #list, 1, -1 do
        local m = list[i]
        if type(m) == "table" and m.res == res then n = n + 1 else break end
    end
    return n
end

-- From the scan (look = the first look this session: only the snapshot).
function M.Mine(t, look)
    if not store then return end
    X.quiet = store.v2 == nil or store.base == nil
    local snap = X.snap
    local life = ns.db and ns.db.life
    local odd = type(life) == "table" and type(life.odd) == "table" and life.odd or {}
    local key = ns.myFull or ns.myName
    local gdb = ns.gdb
    local B = key and gdb and type(gdb.bgChars) == "table" and gdb.bgChars[key]
    B = type(B) == "table" and B or {}

    -- ladders of your own
    Rungs("quests", Quests(t), X.quiet)
    Rungs("flights", Num(ns.db and ns.db.flights) or 0, X.quiet)
    Rungs("hearth", Num(odd.hearth) or 0, X.quiet)
    Rungs("gmiles", math.floor((Num(ns.db and ns.db.ghostYards) or 0) / 1760), X.quiet)
    Rungs("met", Num(odd.metN) or 0, X.quiet)
    local given, people = 0, 0
    for _, p in pairs(M.Pairs()) do
        given = given + (p.g or 0)
        if (p.g or 0) + (p.r or 0) > 0 then people = people + 1 end
    end
    Rungs("mugsup", given, X.quiet)
    Rungs("sales", store.n.sales or 0, X.quiet)
    Rungs("camps", Camps30(), X.quiet)
    if people >= 50 then Once("people50") end
    local allies = 0
    for _, p in ipairs(ns.Allies and ns.Allies.List and ns.Allies.List() or {}) do if p.st == "ok" then allies = allies + 1 end end
    if allies >= 10 then Once("allies10") end

    -- time spent
    local a = Acts()
    local days = math.floor(a.air / 86400)
    if days >= 1 and Grew("air", days) then Did("air", days == 1 and "A whole day" or (days .. " whole days")) end
    if days < 1 then Grew("air", 0) end
    if a.town >= 86400 then Once("town") end
    if a.dead >= 5 * 3600 then Once("ghost") end
    local today = date("%Y-%m-%d")
    if store.n.dayK ~= today then store.n.dayK, store.n.idle0 = today, a.idle end
    if a.idle - (store.n.idle0 or a.idle) >= 7200 then Monthly("afk") end
    if store.n.pl then
        local d = math.floor(store.n.pl / 86400)
        if d >= 1 and Grew("days", d) then Did("day", d == 1 and "a full day" or (d .. " full days"), d) end
        if d < 1 then Grew("days", 0) end
        local lv = Num(Get(UnitLevel, "player")) or 0
        if store.n.pl >= 15 * 86400 and lv >= 10 and lv < 60 then Once("slow") end
    end

    -- money, years, lands
    if t.money >= 10000000 then Once("gold1k") end
    if X.born and time() - X.born >= 365 * 86400 then Once("year") end
    local maps = ns.db and type(ns.db.maps) == "table" and ns.db.maps or {}
    local all = true
    for _, c in ipairs(M.ZONES) do
        local every = true
        for _, id in ipairs(c[2]) do if maps[id] == nil then every = false break end end
        if every then Once("cont", c[1]) else all = false end
    end
    if all then Once("world") end

    -- dungeons: each first clear, then all of them
    for id, d in pairs(t.dg) do
        if d.clear and Str(d.name) and not M.RAIDS[id] then Once("dgclear", Clean(d.name)) end
    end
    local every = true
    for _, id in ipairs(M.DUNGEONS5) do if not (t.dg[id] and t.dg[id].clear) then every = false break end end
    if every then Once("alldg") end

    -- battlegrounds: a first win in each, then every one
    local fields = ns.Battle and ns.Battle.FIELDS or {}
    local allbg = #fields > 0
    for _, f in ipairs(fields) do
        local x = t.bg[f.key]
        if x and x.w > 0 then
            local k = "do:bgfirst:" .. Clean(f.name)
            if t.wins <= 1 and not store.firsts[k] then store.firsts[k] = time()   -- your first win is "first" already
            else Once("bgfirst", Clean(f.name)) end
        else
            allbg = false
        end
    end
    if allbg then Once("allbg") end

    if X.quiet then
        store.v2 = time()
        pcall(M.Gear, true)   -- seed already-equipped epics/legendaries/full sets quietly (no upgrade flood)
        -- a seasoned character has won a blue before
        local lv = Num(Get(UnitLevel, "player")) or 1
        if lv >= 30 or (t.runs or 0) >= 5 then store.firsts["do:blue1"] = store.firsts["do:blue1"] or 0 end
        local q = type(B.queue) == "table" and B.queue or {}
        for _, w in ipairs(q) do if type(w) == "table" and Num(w.w) then store.n.qmax = math.max(store.n.qmax or 0, w.w) end end
    end
    X.quiet = false

    -- what changed since the last look
    local victims = ns.db and type(ns.db.victims) == "table" and ns.db.victims or {}
    local queue = type(B.queue) == "table" and B.queue or {}
    local matchLast = t.matchList[#t.matchList]
    local qLast = queue[#queue]
    local now = { matches = #t.matchList, matchTotal = t.matches or 0, matchLast = matchLast,
        queue = #queue, qLast = qLast, kos = {}, vic = {} }
    for n, v in pairs(t.kos) do now.kos[n] = v end
    for n, v in pairs(victims) do if Num(v) then now.vic[n] = v end end
    if snap and not look then
        -- battlegrounds in a row
        if now.matches > snap.matches or now.matchTotal > (snap.matchTotal or 0) or (matchLast and matchLast ~= snap.matchLast) then
            if type(matchLast) == "table" and matchLast.res == "won" then
                local s = Streak(t.matchList, "won")
                if s == 5 or s == 10 or s == 20 then Did("bgrow", nil, s) end
            elseif type(matchLast) == "table" and matchLast.res == "lost" then
                if Streak(t.matchList, "lost") == 8 then Did("bglost8") end
            end
        end
        -- an hour in the queue: the first, then each new longest
        if now.queue > snap.queue or (qLast and qLast ~= snap.qLast) then
            local start = 1
            if snap.qLast then
                for i = #queue, 1, -1 do
                    if queue[i] == snap.qLast then start = i + 1 break end
                end
            elseif now.queue > snap.queue then
                start = math.max(1, snap.queue + 1)
            end
            for i = start, #queue do
                local w = queue[i]
                if type(w) == "table" and Num(w.w) and w.w >= 3600 and w.w > (store.n.qmax or 0) then
                    store.n.qmax = w.w
                    Did("queue", nil, math.floor(w.w / 60))
                end
            end
        end
        -- a grudge 30 days old settled at last
        for name, n in pairs(now.kos) do
            if n > (snap.kos[name] or 0) then
                local r = gdb and type(gdb.kos) == "table" and gdb.kos[name]
                if type(r) == "table" and Num(r.added) and time() - r.added >= 30 * 86400 then Did("oldgrudge", Clean(Show(name))) end
            end
        end
        -- your nemesis, slain (at most once a week each)
        local nem = Nemesis()
        for name, v in pairs(now.vic) do
            if v > (snap.vic[name] or 0) and nem and Key(name) == nem then
                store.n.nem = type(store.n.nem) == "table" and store.n.nem or {}
                if time() - (store.n.nem[nem] or 0) >= 7 * 86400 then
                    store.n.nem[nem] = time()
                    Did("nemesis", Clean(M.FirstName(Show(name))))
                end
            end
        end
    end
    X.snap = now
end

-- A run's drops and rolls: evaluated live in M.OnDrop(drop, run) as each roll
-- finishes, and checked again on run close in M.MyRun(id, d, e) for any unseen
-- drops (e.g. after a /reload) without double-firing.
-- Lost rolls (Joe, Dec 28: "10 rolls lost in a roll might be a little.. low of
-- a bar"): a streak as unlikely as 20 in a row among five rollers, about 1 in
-- 87. That's 16 among four and 43 among ten, so a raid night isn't one.
M.LOST_ODDS = 0.8 ^ 20 * 1.0001
M.CONTESTED = 2   -- Need rolls on a drop (yours included) for it to be contested
local seenDrops = setmetatable({}, { __mode = "k" })
local runBlues = {}   -- run.t -> blues won so far

local function EvalDrop(drop)
    if type(drop) ~= "table" or seenDrops[drop] then return false end
    seenDrops[drop] = true
    local q = drop.q or 0
    local mine, kind = tonumber(drop.roll), drop.kind
    if mine and (kind == "need" or kind == "greed") then
        local needs, greeds = 0, 0
        for _, s in ipairs(type(drop.all) == "table" and drop.all or {}) do
            local _, _, _, k = strsplit(";", tostring(s))
            if k == "need" then needs = needs + 1 elseif k == "greed" then greeds = greeds + 1 end
        end
        local contested = kind == "need" and needs >= M.CONTESTED
        local won = drop.me and true or false
        if kind == "need" and mine == 100 then Did("need100") end
        if kind == "need" and mine == 99 and not won then Did("roll99") end
        if kind == "greed" and mine == 100 then Did("greed100") end
        if contested and q >= 3 then
            if mine == 1 then Did("roll1") end
            if won and mine <= 5 then Did("lowwin", nil, mine) end
        end
        -- any loot roll, Need or Greed (Gemini 05:29Z: blue+ Need only was near unreachable)
        if won then store.n.lost, store.n.lostp = 0, 1
        elseif kind == "need" or needs == 0 then   -- a Greed can't beat a Need: no roll lost
            if not store.n.lostp then store.n.lost = 0 end   -- counted by the old bar until now
            local rollers, was = kind == "need" and needs or greeds, store.n.lostp or 1
            if rollers < 2 then rollers = 5 end   -- the list didn't come
            store.n.lost, store.n.lostp = store.n.lost + 1, was * (1 - 1 / rollers)
            if was > M.LOST_ODDS and store.n.lostp <= M.LOST_ODDS then Did("lost10", nil, store.n.lost) end
        end
    end
    return drop.me and q >= 3 and true or false
end

function M.OnDrop(drop, run)
    if not (store and type(drop) == "table") then return end
    if EvalDrop(drop) then
        if drop.kind == "need" then Once("blue1") end   -- one you wanted, not a Greed
        local rt = type(run) == "table" and run.t or 0
        runBlues[rt] = (runBlues[rt] or 0) + 1
    end
end

function M.MyRun(id, d, e)
    if not (store and type(e) == "table") then return end
    local name = Clean(d.name or "the dungeon")
    if e.clear and (e.wipes or 0) >= 3 then Did("wipes3", nil, e.wipes) end
    -- the fastest clear yet, once there were three before and by 10%
    local gdb = ns.gdb
    local key = ns.myFull or ns.myName
    local R = key and gdb and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    local rec = type(R) == "table" and type(R.dg) == "table" and R.dg[id] or nil
    store.n.clr = type(store.n.clr) == "table" and store.n.clr or {}
    store.n.best = type(store.n.best) == "table" and store.n.best or {}
    local clr = store.n.clr
    if clr[id] == nil then   -- first sight: the clears Deeds still has, before this one
        local n = 0
        for i = 1, #(d.log or {}) - 1 do if type(d.log[i]) == "table" and d.log[i].clear and not d.log[i].farm then n = n + 1 end end
        clr[id] = n
    end
    -- (the same rule as Fastest: a full clear, against its own kind)
    -- (a farm's run is neither a time to beat nor one that beats it)
    local kind = not e.farm and ns.DungeonLore and ns.DungeonLore.Full(id, d.name, e.bosses)
    if kind and Num(e.len) and e.len > 0 then
        local at = id .. kind
        local prev = store.n.best[at]
        local f = rec and type(rec.fast) == "table" and rec.fast[kind]
        if prev == nil and f and Num(f.len) and f.len < e.len then prev = f.len end
        if clr[id] >= 3 and prev and e.len <= prev / M.RECORD_BY then Did("fast", name) end
        store.n.best[at] = math.min(prev or e.len, e.len)
    end
    if e.clear and not e.farm then clr[id] = clr[id] + 1 end
    -- rolls, in the order they came (drops already evaluated live are skipped)
    local rt = e.t or 0
    local live = runBlues[rt] or 0
    runBlues[rt] = nil
    local blues = 0
    for _, drop in ipairs(type(e.drops) == "table" and e.drops or {}) do
        if seenDrops[drop] then
            if type(drop) == "table" and drop.me and (drop.q or 0) >= 3 then blues = blues + 1 end
        elseif EvalDrop(drop) then
            blues = blues + 1
            if drop.kind == "need" then Once("blue1") end
        end
    end
    if math.max(blues, live) == 0 then
        if Count("dry") == 10 then Did("dry") end
    else
        store.n.dry = 0
    end
    -- the main hand when a cleared run ended
    if e.clear then
        local link = Str(Get(GetInventoryItemLink, "player", 16))
        if link then
            local _, _, _, _, _, classID, subID = ItemInstant(link)
            if classID == 2 and subID == 20 then Did("pole") end
        end
    end
end

-- Runs added from before Warpath kept them (Deeds.lua, TakeJournal): known,
-- not news. No first, no rung and no pair ladder is told for them.
function M.OldRuns()
    local t = store and store.base and Totals()
    if not t then return end
    Rungs("runs", t.runs, true)
    if t.runs > 0 then store.firsts.dg = store.firsts.dg or 0 end
    local every = true
    for _, d in pairs(t.dg) do
        if d.clear and Str(d.name) then
            local k = "do:dgclear:" .. Clean(d.name)
            store.firsts[k] = store.firsts[k] or 0
        end
    end
    for _, id in ipairs(M.DUNGEONS5) do if not (t.dg[id] and t.dg[id].clear) then every = false break end end
    if every then store.firsts["do:alldg"] = store.firsts["do:alldg"] or 0 end
    -- the times to beat
    store.n.best = type(store.n.best) == "table" and store.n.best or {}
    local R = ns.Deeds.Rec()
    for id, d in pairs(R and R.dg or {}) do
        for kind, f in pairs(type(d.fast) == "table" and d.fast or {}) do
            if not f.old then store.n.best[id .. kind] = math.min(store.n.best[id .. kind] or f.len, f.len) end
        end
    end
    if not seen then return end
    for id, d in pairs(t.dg) do seen.dg[id] = d.runs end
    for name, m in pairs(t.mates) do seen.mates[name] = type(m) == "table" and m.n or 0 end
end

-- Gear: a full set by quality (no shirt, tabard or ammo; the off hand may
-- be empty behind a two-hander); in rags: every armour piece at 0.
M.SET_SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
M.ARMOUR = { 1, 3, 5, 6, 7, 8, 9, 10 }
M.RAGS_MIN = 5
function M.Gear(quiet)
    if not store then return end
    local low, high = 9, 0
    for _, slot in ipairs(M.SET_SLOTS) do
        local q = Num(Get(GetInventoryItemQuality, "player", slot))
        if q and q > high then high = q end
        if not q and slot == 17 then
            local link = Str(Get(GetInventoryItemLink, "player", 16))
            local loc = link and select(4, ItemInstant(link))
            q = loc == "INVTYPE_2HWEAPON" and low or nil
        end
        if not q then low = 0 else low = math.min(low, q) end
    end
    if quiet or X.quiet then
        if high >= 4 and not store.firsts.epic then store.firsts.epic = 0 end
        if high >= 5 and not store.firsts["do:legend"] then store.firsts["do:legend"] = 0 end
        if low >= 2 and not store.firsts["do:fullset:green"] then store.firsts["do:fullset:green"] = 0 end
        if low >= 3 and not store.firsts["do:fullset:blue"] then store.firsts["do:fullset:blue"] = 0 end
        if low >= 4 and not store.firsts["do:fullset:epic"] then store.firsts["do:fullset:epic"] = 0 end
        return
    end
    -- Only fire the highest newly-reached set tier (mark lower tiers quietly
    -- so equipping a missing slot never burns all 3 hourly notes at once).
    local top
    if low >= 4 and not store.firsts["do:fullset:epic"] then top = "epic"
    elseif low >= 3 and not store.firsts["do:fullset:blue"] then top = "blue"
    elseif low >= 2 and not store.firsts["do:fullset:green"] then top = "green" end
    if low >= 2 and top ~= "green" and not store.firsts["do:fullset:green"] then store.firsts["do:fullset:green"] = time() end
    if low >= 3 and top ~= "blue" and not store.firsts["do:fullset:blue"] then store.firsts["do:fullset:blue"] = time() end
    if top then Once("fullset", top) end
end
function M.Rags()
    if not store then return end
    local n = 0
    for _, slot in ipairs(M.ARMOUR) do
        local cur, max = Get(GetInventoryItemDurability, slot)
        if Num(max) and max > 0 then
            if (Num(cur) or 1) > 0 then return end
            n = n + 1
        end
    end
    if n >= M.RAGS_MIN then Monthly("rags") end
end

-- money: a big spend at a vendor, trainer or auction house; the last silver
local open = {}   -- frames open: merchant, trainer, auction, mail, trade
M.SPEND = 5000000      -- 500 gold
M.BROKE_FROM = 500000  -- had 50 gold this session
function M.Money()
    if not store then return end
    local m = Num(Get(GetMoney))
    if not m then return end
    local was = X.money
    X.money, X.peak = m, math.max(X.peak or 0, m)
    if not was then return end
    if was - m >= M.SPEND and (open.merchant or open.trainer or open.auction) and not (open.mail or open.trade) then
        X.spend = { at = time() }   -- told after SPEND_WAIT, unless it bought a fast mount
    end
    if m < 100 and (X.peak or 0) >= M.BROKE_FROM and not (open.mail or open.trade) then Monthly("broke") end
end
M.SPEND_WAIT = 30

-- Probe first (FINAL.md "probe"): built, held off until a probe answers.
-- 3.10.1: fastmount is read from the ride's speed now (M.Ride), not held.
M.HOLD = {}

local frame = CreateFrame("Frame")
local events = {
    UNIT_LEVEL = function(unit)
        if type(unit) ~= "string" or not (unit:match("^party%d$") or unit:match("^raid%d+$")) then return end
        local name = Str(Get(UnitName, unit))
        local lv = Num(Get(UnitLevel, unit))
        if not (name and lv) or IsMe(name) then return end
        local _, class = Get(UnitClass, unit)
        M.Level({ name = Show(ns.FullName and ns.FullName(unit) or name), class = Str(class) }, lv)
    end,
    PLAYER_LEVEL_UP = function(level)
        if Num(level) and level >= 10 then M.Tell("lvl", Detail(level)) end
    end,
    RESURRECT_REQUEST = function(name)
        -- the caster, when the client names them (MendProbe Q8 asks whether it does)
        name = Str(name)
        -- next version: outside dungeons and battlegrounds only (inside it's routine)
        local okI, inside = pcall(IsInInstance)
        if S.inInstance or (okI and inside == true) then rez = nil return end
        if name and Companion(name) then
            local rName, rCls = ResolveName(name)
            local full = Show(rName or name)
            local u = InGroup(full)
            rez = { who = { name = full, class = (u and u.class) or rCls }, at = GetTime() }
        end
    end,
    PLAYER_ALIVE = function()
        -- accepted: you're alive and not a ghost any more
        if rez and GetTime() - rez.at < 60 and not Get(UnitIsDeadOrGhost, "player") then
            M.Moment("rez", rez.who)
            rez = nil
        end
        if fell and GetTime() - fell.at < 120 then fell.up = true end
    end,
    PLAYER_UNGHOST = function()
        -- raised after you'd released: only this event says so
        if rez and GetTime() - rez.at < 60 and not Get(UnitIsDeadOrGhost, "player") then M.Moment("rez", rez.who) end
        rez = nil
    end,
    PLAYER_LOGOUT = function()
        local G = ns.Gesture
        if G and G.OfferOpen and G.OfferOpen() then M.Requeue(G.offer.rows) end
        for i = #arriveQ, 1, -1 do RecordGot(table.remove(arriveQ, i)) end
    end,
    PLAYER_DEAD = function()
        -- fell together: only outside instances, and only a nearby Warpath companion
        if S.inInstance then fell = nil return end
        for _, p in ipairs(Units()) do
            if M.HasWarpath(p.name) and Get(UnitIsDeadOrGhost, p.unit) and (Get(UnitIsVisible, p.unit) ~= false) then
                fell = { who = p, at = GetTime() }
                return
            end
        end
    end,
    GROUP_ROSTER_UPDATE = function()
        pcall(M.PingGroup)
    end,
    PLAYER_UPDATE_RESTING = function()
        -- once a session, and only after a run or a battleground
        if not Get(IsResting) or session.inn or not session.ran then return end
        local list = {}
        for _, p in ipairs(Units()) do
            if Get(UnitIsConnected, p.unit) ~= false and (Get(CheckInteractDistance, p.unit, 4) or Get(UnitIsVisible, p.unit)) then
                list[#list + 1] = p
            end
        end
        local who = Best(list)
        if who then session.inn = true M.Moment("inn", who) end
    end,
    CHAT_MSG_SYSTEM = System,
    CHAT_MSG_TEXT_EMOTE = function(text, sender) M.OnEmote(text, sender) end,
    CHAT_MSG_SKILL = Skill,
    CHAT_MSG_COMBAT_FACTION_CHANGE = Faction,
    PLAYER_REGEN_DISABLED = function()
        flushToken = flushToken + 1   -- cancel any pending breather flush
    end,
    PLAYER_REGEN_ENABLED = function()
        if Waiting() then
            flushToken = flushToken + 1
            local tok = flushToken
            if C_Timer and C_Timer.After then
                C_Timer.After(M.COMBAT_BREATHER, function()
                    if tok ~= flushToken or InCombat() then return end
                    M.FlushArrive()
                end)
            else
                M.FlushArrive()
            end
        end
        M.ScanSoon()
    end,
    ENCOUNTER_END = function() M.ScanSoon() end,
    PLAYER_EQUIPMENT_CHANGED = function(slot)
        local q = Num(Get(GetInventoryItemQuality, "player", slot))
        if q and q >= 4 then First("epic") end
    end,
}
frame:SetScript("OnEvent", function(_, event, ...)
    local fn = events[event]
    if fn and store then Held(fn, ...) end
end)

-- Next version: the events your own moments listen to (added beside the
-- ones above; each runs under its own pcall).
local function Also(ev, fn)
    local old = events[ev]
    events[ev] = function(...)
        if old then pcall(old, ...) end
        fn(...)
    end
end
M.DISCOVER_SECS = 3
local function Discovered()
    -- a level gained by an exploration XP line (level 20 and up)
    local lv = Num(Get(UnitLevel, "player")) or 0
    if lv >= 20 and X.disc and X.lvlAt and math.abs(X.disc - X.lvlAt) <= M.DISCOVER_SECS then
        X.disc, X.lvlAt = nil, nil
        Did("explvl")
    end
end
Also("PLAYER_LEVEL_UP", function() X.lvlAt = GetTime() Discovered() end)
Also("CHAT_MSG_SKILL", function() X.skillDue = GetTime() + 1 end)   -- read the new rank soon
Also("CHAT_MSG_SYSTEM", function(text)
    text = Str(text)
    if not (text and store) then return end
    local p = Pat("ERR_AUCTION_SOLD_S", "A buyer has been found for your auction of %s.")
    if p and text:match(p) then Rungs("sales", Count("sales")) end
    p = Pat("ERR_AUCTION_OUTBID_S", "You have been outbid on %s.")
    local item = p and text:match(p)
    if item then
        local day = date("%Y-%m-%d")
        if store.n.obDay ~= day then store.n.obDay, store.n.ob = day, {} end
        store.n.ob = type(store.n.ob) == "table" and store.n.ob or {}
        local k = Clean(item, 60)
        store.n.ob[k] = (store.n.ob[k] or 0) + 1
        if store.n.ob[k] == 5 then Did("outbid") end
    end
    p = Pat("ERR_ZONE_EXPLORED_XP", "Discovered %s: %d experience gained")
    if p and text:match(p) then X.disc = GetTime() Discovered() end
end)
Also("CHAT_MSG_COMBAT_FACTION_CHANGE", function(text)
    local p = Pat("FACTION_STANDING_CHANGED", "You are now %s with %s.")
    local standing, faction   -- both captures (3.10.1: "and" kept only the first)
    if p and Str(text) then standing, faction = text:match(p) end
    if faction and standing == (_G.FACTION_STANDING_LABEL7 or "Revered") then Once("revered", Clean(faction)) end
end)
Also("PLAYER_EQUIPMENT_CHANGED", function(slot)
    local q = Num(Get(GetInventoryItemQuality, "player", slot))
    if q and q >= 5 then Once("legend") end
    X.gearDue = GetTime() + 2
end)
local function LinkQuality(link)
    local iq = tonumber(link:match("|cnIQ(%d)"))
    if iq then return iq end
    local c = link:lower()
    if c:find("|cffff8000", 1, true) then return 5 end
    if c:find("|cffa335ee", 1, true) then return 4 end
    local id = tonumber(link:match("item:(%d+)"))
    if id and C_Item and C_Item.GetItemQualityByID then
        local q = Num(Get(C_Item.GetItemQualityByID, id))
        if q then return q end
    end
    return nil
end
Also("CHAT_MSG_LOOT", function(text)
    text = Str(text)
    if not text then return end
    local p = Pat("LOOT_ITEM_SELF", "You receive loot: %s.")
    local p2 = Pat("LOOT_ITEM_SELF_MULTIPLE", "You receive loot: %sx%d.")
    local link = (p and text:match(p)) or (p2 and text:match(p2))
    if not link then return end
    local q = LinkQuality(link)
    if q and q >= 5 then Once("legend")
    elseif q == 4 and not S.inInstance and IsEquippable(link) then Did("wepic") end
    M.ScanSoon()
end)
Also("UNIT_SPELLCAST_SUCCEEDED", function(unit, _, spell)
    if unit ~= "player" or spell ~= 8690 or Secret(spell) then return end
    -- the hearthstone, cast where it would take you
    local home = Str(Get(GetBindLocation))
    if not home then return end
    for _, fn in ipairs({ GetSubZoneText, GetZoneText, GetMinimapZoneText }) do
        if Str(Get(fn)) == home then
            if Count("hhome") == 10 then Did("hhome") end
            return
        end
    end
end)
Also("PLAYER_MONEY", function() M.Money() end)
for ev, k in pairs({ MERCHANT_SHOW = "merchant", TRAINER_SHOW = "trainer", AUCTION_HOUSE_SHOW = "auction", MAIL_SHOW = "mail",
    TRADE_SHOW = "trade" }) do
    Also(ev, function() open[k] = true end)
end
for ev, k in pairs({ MERCHANT_CLOSED = "merchant", TRAINER_CLOSED = "trainer", AUCTION_HOUSE_CLOSED = "auction",
    MAIL_CLOSED = "mail", TRADE_CLOSED = "trade" }) do
    Also(ev, function() open[k] = nil end)
end
-- the corpse run: from release (a ghost) to back at your body
M.CORPSE_MIN = 300
Also("PLAYER_DEAD", function() X.releaseAt = nil end)
Also("PLAYER_ALIVE", function()
    if Get(UnitIsGhost, "player") then X.releaseAt = GetTime() end
end)
Also("PLAYER_UNGHOST", function()
    local at = X.releaseAt
    X.releaseAt = nil
    if not (store and at) then return end
    local secs = GetTime() - at
    local old = store.n.corpse
    if secs >= M.CORPSE_MIN and (not old or secs >= old * M.RECORD_BY) then
        store.n.corpse = secs
        Did("corpse", nil, math.floor(secs / 60))
    elseif secs >= M.CORPSE_MIN and secs > old then
        store.n.corpse = secs
    end
end)
-- talents reset at a class trainer (the trainer's own question came first)
Also("CONFIRM_TALENT_WIPE", function() X.wipeAsk = GetTime() end)
Also("CHARACTER_POINTS_CHANGED", function()
    local pts = Num(Get(UnitCharacterPoints, "player"))
    local was = X.points
    X.points = pts
    if not (pts and was and store) then return end
    if pts - was >= 2 and X.wipeAsk and GetTime() - X.wipeAsk <= 120 then
        X.wipeAsk = nil
        if Count("respec") == 5 then Did("respec") end
    end
end)
Also("UPDATE_INVENTORY_DURABILITY", function() M.Rags() end)
Also("TIME_PLAYED_MSG", function(total)
    if Num(total) and store then store.n.pl = total end
end)
Also("SKILL_LINES_CHANGED", function() X.skillDue = GetTime() + 1 end)

-- Each second (Tick): the clock moments, places, the held notes.
function M.MineTick(dt)
    if not store then return end
    local now = GetTime()
    if store.n.pl then store.n.pl = store.n.pl + dt end
    X.sess = (X.sess or 0) + dt
    if X.sess >= 8 * 3600 then Monthly("long8") end
    if X.sess >= 600 and date("%H") == "03" then Monthly("late") end
    local okI, inside, kind = pcall(IsInInstance)
    if okI and inside == true and kind == "raid" then store.firsts["do:raid"] = store.firsts["do:raid"] or time() end   -- the clear is the moment (RaidLook)
    if not S.inInstance then
        local side = Str(Get(UnitFactionGroup, "player"))
        local map = Num(Get(C_Map and C_Map.GetBestMapForUnit, "player"))
        local cap = side and map and M.CAPITALS[side] and M.CAPITALS[side][map]
        if cap then Once("enemycap", cap) end
    end
    if X.gearDue and now >= X.gearDue then X.gearDue = nil pcall(M.Gear) end
    if not X.skillT or now - X.skillT >= 30 or (X.skillDue and now >= X.skillDue) then
        X.skillT, X.skillDue = now, nil
        pcall(SkillChecks)
    end
    pcall(M.Ride)
    if X.spend and time() - X.spend.at >= M.SPEND_WAIT then
        local s = X.spend
        X.spend = nil
        -- a fast mount or riding training the same day wins (FINAL.md)
        if store.n.ridingDay ~= date("%Y-%m-%d") then Did("spend") end
    end
    if X.back and now >= X.back.at then
        local b = X.back
        X.back = nil
        Did("back", nil, b.days)
    end
    if not X.seenT or now - X.seenT >= 60 then X.seenT = now store.n.seen = time() end
    M.Flush()
    pcall(M.WelcomeTick)
end

-- At login: when Warpath first saw you, money, and a long time away.
M.AWAY = 30 * 86400
M.AWAY_WAIT = 30   -- seconds after login, so the guild channel is up
function M.Bound()
    if not store then return end
    X.born, X.money, X.peak, X.snap, X.sess = Born(), nil, nil, nil, 0
    X.points = Num(Get(UnitCharacterPoints, "player"))
    pcall(M.Money)
    AskRaids()
    local last = Num(store.n.seen)
    if last and time() - last >= M.AWAY then
        X.back = { at = GetTime() + M.AWAY_WAIT, days = math.floor((time() - last) / 86400) }
    end
    store.n.seen = time()
end

-- A raid's first full clear, over one night or several: the game's own list
-- of saved raids says how many bosses there are and how many you've killed
-- (Joe's probe, Dec 19: "Hyjal Summit", 13 bosses, 2 down). The first look
-- marks what's already cleared quietly.
function M.RaidLook()
    if not store then return end
    local n = Num(Get(GetNumSavedInstances))
    if not n then return end
    for i = 1, n do
        local ok, name, _, _, _, _, _, _, isRaid, _, _, bosses, down = pcall(GetSavedInstanceInfo, i)
        bosses, down = Num(bosses), Num(down)
        if ok and Str(name) and isRaid and bosses and down and bosses > 0 and down >= bosses then
            local k = "do:raidclear:" .. Clean(name)
            if store.n.raidLook then Once("raidclear", Clean(name)) else store.firsts[k] = store.firsts[k] or 0 end
        end
    end
    store.n.raidLook = store.n.raidLook or time()
end
local function AskRaids() Get(RequestRaidInfo) end
Also("UPDATE_INSTANCE_INFO", function() M.RaidLook() end)
Also("ENCOUNTER_END", function(_, _, _, _, won)
    local okI, inside, kind = pcall(IsInInstance)
    if won ~= 1 or not (okI and inside == true and kind == "raid") or not (C_Timer and C_Timer.After) then return end
    C_Timer.After(3, AskRaids)    -- the list is brought up to date a moment later
    C_Timer.After(20, AskRaids)
end)

for e in pairs(events) do pcall(frame.RegisterEvent, frame, e) end

-- Your own killer (Record.lua via Life.Died): avenged if a guildmate or
-- ally kills them within AVENGE_SECS (their kill message, Share.lua).
local killer
function M.Died(m)
    if type(m) == "table" and m.pvp and Str(m.kf) then
        killer = { name = m.kf, at = GetTime() }
        M.KilledBy(m.kf)   -- next version: for the nemesis
    end
end
function M.TheyKilled(sender, victim)
    if not (killer and Str(victim) and Str(sender)) or IsMe(sender) then return end
    if GetTime() - killer.at > M.AVENGE_SECS then killer = nil return end
    local match = Key(victim) == Key(killer.name)
        or (not victim:find("[%s%-]") and FirstKey(victim) == FirstKey(killer.name))
    if match and Companion(sender) then
        killer = nil
        local rName, rCls = ResolveName(sender)
        local full = Show(rName or sender)
        local u = InGroup(full)
        M.Moment("avenged", { name = full, class = (u and u.class) or rCls })
    end
end

-- /toast typed at a companion is a raise too (sketch C, Joe 21:50Z)
-- Forever's client has no /toast (Joe 00:55Z Dec 20: "Type '/help' for a
-- listing..."): there's no TOAST emote token. So the emote played is TOAST
-- where the client lists it, else the first of M.STAND_INS it does list
-- (DRINK: "You raise a drink to <name>. Cheers!"), and Warpath registers
-- /toast itself, which raises a mug at a companion and otherwise just plays
-- that emote.
M.STAND_INS = { "TOAST", "DRINK", "CHEER" }
local function Listed(token)
    for i = 1, 1000 do   -- the client's numbering has gaps
        if _G["EMOTE" .. i .. "_TOKEN"] == token then return true end
    end
    return false
end
M.Listed = Listed
function M.EmoteToken()   -- looked up each time: it's only on a raise
    for _, t in ipairs(M.STAND_INS) do
        if Listed(t) then return t end
    end
    return "DRINK"
end
function M.EmoteSlash() return "/" .. M.EmoteToken():lower() end

M.raising = false
-- The Warpath 3.10+ companion a /toast or /drink is aimed at: the name typed,
-- else your player target. Returns nil for non-Warpath targets so the game's
-- emote still plays without sending dead whispers or faking mug history.
local function Aimed(name)
    local isTgtPlayer = Get(UnitIsPlayer, "target") and true or false
    local tFull = isTgtPlayer and ns.FullName and Str(ns.FullName("target")) or nil
    local tName = Str(Get(UnitName, "target"))
    local raw = Str(name) or tFull or tName
    if not raw or (not name and not isTgtPlayer) then return nil end
    local rName, rCls = ResolveName(raw)
    local full = Show(rName or raw)
    if not Str(full) or IsMe(full) or not Companion(full) or not M.HasWarpath(full) then return nil end
    local u = InGroup(full)
    local tDisp = Show(tFull or tName)
    local isTgt = isTgtPlayer and tDisp and Key(tDisp) == Key(full)
    local _, class = nil, nil
    if isTgt then _, class = Get(UnitClass, "target") end
    return { name = (u and u.name) or full, class = (u and u.class) or Str(class) or rCls }
end
-- Joe 01:05Z Dec 20: "/drink and all synonyms that have valid emotes":
-- any slash word the client routes to these tokens (/drink, /shindig...)
-- typed at a companion raises a mug too.
M.RAISE_TOKENS = { TOAST = true, DRINK = true }
local function Toasted(token, name)
    if M.raising or not M.RAISE_TOKENS[token] or not store then return end
    local who = Aimed(name)
    if not who then return end
    -- 3.10.2: typed at whoever just sent you a mug, it's your mug back
    if ns.Gesture and ns.Gesture.AnswerArrival and ns.Gesture.AnswerArrival(who.name, true) then return end
    if not M.CanSendManual(who.name) then return end
    if ns.Gesture and ns.Gesture.Raise then ns.Gesture.Raise(who, nil, false, 1, "toast", "", true) end
end
local hooked = false
local function Hook()   -- at login: DoEmote is the client's, there by then
    if hooked or not (hooksecurefunc and DoEmote) then return end
    hooked = pcall(hooksecurefunc, "DoEmote", Toasted)
end

-- Typed /toast where the client has none: at a companion it's a raise
-- (the emote plays from Gesture.Raise), at anyone else just the emote.
function M.TypedToast(msg)
    local name = Str(type(msg) == "string" and msg:match("^%s*(.-)%s*$") or nil)
    local who = store and Aimed(name)
    if who and ns.Gesture and ns.Gesture.AnswerArrival and ns.Gesture.AnswerArrival(who.name, false) then
        return
    elseif who and ns.Gesture and ns.Gesture.Raise then
        local ok, left = M.CanSendManual(who.name)
        if not ok then
            if ns.Print then ns.Print(("You just raised a mug to %s. Wait %ds."):format(M.FirstName(who.name), left)) end
            return
        end
        ns.Gesture.Raise(who, nil, false, 1, "toast", "", false)
    elseif DoEmote then
        M.raising = true
        pcall(DoEmote, M.EmoteToken(), name)
        M.raising = false
    end
end
if not Listed("TOAST") and SlashCmdList then
    SLASH_WARPATHTOAST1 = "/toast"
    SlashCmdList.WARPATHTOAST = M.TypedToast
end

-- The emote at them: your target if it's them, else by name
-- (how Forever spells a name for an emote is a probe question).
function M.Emote(who)
    M.raising = true
    local isPlayer = Get(UnitIsPlayer, "target")
    local tFull = isPlayer and ns.FullName and Str(ns.FullName("target")) or nil
    local tName = isPlayer and Str(Get(UnitName, "target")) or nil
    local tDisp = Show(tFull or tName)
    local okT = isPlayer and tDisp and who and Str(who.name) and Key(tDisp) == Key(who.name)
    if DoEmote then
        local t = M.EmoteToken()
        if okT then pcall(DoEmote, t) else pcall(DoEmote, t, who.name) end
    end
    M.raising = false
end

---------------------------------------------------------------------------
-- The welcome mug (3.10.1, Joe 06:15Z Dec 19): the first login with the mug
-- update tells your guild and group "<you> got the mug update!", once per
-- account (WarpathGlobal.mugWelcome), so an alt never tells it again. It
-- isn't a scan moment, so the quiet first look after the update can't
-- swallow it.
-- Saved until someone mugs you (Joe 06:15Z: "if I log in and nobody is
-- there to mug me it should save it"): told only while another guildmate or
-- group member is online, and told again (at most every WELCOME_GAP) when
-- who's online changes, until a welcome mug lands, WELCOME_SENDS tellings or
-- WELCOME_DAYS days. 3.10.0 ignores "do:" notes, so only a peer who also runs
-- the update is offered it: guild, group and allies (Joe 06:47Z). Each player
-- is offered one account's welcome once, and at most WELCOME_DAY a day, so
-- a whole guild updating on the same night can't flood anyone.
-- A brand-new install (from 3.10.1 on) sends "<you> joined Warpath!"
-- instead, the same way (Joe 06:50Z: "it lives on").
---------------------------------------------------------------------------
M.WELCOME_WAIT, M.WELCOME_GAP, M.WELCOME_SENDS, M.WELCOME_DAYS, M.WELCOME_DAY = 30, 600, 40, 14, 3
local wel = {}
function M.Welcome()
    local g = ns.gdb
    if type(g) ~= "table" then return nil end
    local w = g.mugWelcome
    if type(w) ~= "table" then
        w = { at = time(), n = 0 }
        if g.installed == false then w.kind = "joined" end   -- new to Warpath: "joined Warpath!"
        g.mugWelcome = w
    end
    -- the account's welcome goes by its first character's name
    if not Str(w.by) then w.by = Str(ns.myFull) and Clean(ns.myFull) or Str(ns.myName) and Clean(ns.myName) or nil end
    return w
end

-- allies online outside your group (and outside guild when guild sharing is on): { p, name }
function M.WelcomeAllies()
    local out = {}
    if not (cfg and cfg.allyShare ~= false and ns.Allies and ns.Allies.List and ns.AlliesSync and ns.AlliesSync.Mug) then return out end
    local guildOn = cfg.share and Get(IsInGuild) and true or false
    for _, p in ipairs(ns.Allies.List()) do
        if p.st == "ok" and p.key then
            for _, c in pairs(p.chars or {}) do
                if Str(c.n) and ns.Allies.Online(c.n) and not InGroup(c.n) and not (guildOn and Guildmate(c.n)) then out[#out + 1] = { p = p, name = c.n } end
            end
        end
    end
    return out
end

local function Online()
    local n = 0
    if cfg and cfg.share and Get(IsInGuild) then
        local _, on = Get(GetNumGuildMembers)
        n = n + math.max((Num(on) or 1) - 1, 0)   -- the count includes you
    end
    if Get(IsInGroup) then n = n + math.max((Num(Get(GetNumGroupMembers)) or 1) - 1, 0) end
    for _, c in ipairs(M.WelcomeAllies()) do n = n + 1 end
    return n
end
M.WelcomeOnline = Online

function M.WelcomeTick()
    local w = store and M.Welcome()
    if not (w and w.by) or w.done then return end
    if time() - (w.at or time()) > M.WELCOME_DAYS * 86400 or (w.n or 0) >= M.WELCOME_SENDS then
        w.done, w.how = time(), "gave up"
        return
    end
    local now = GetTime()
    if not wel.due then wel.due = now + M.WELCOME_WAIT return end   -- the guild channel is up by then
    if now < wel.due or S.inInstance or InCombat() or not (cfg and cfg.mugOn) then return end
    local on = Online()
    if on < 1 then return end   -- nobody there: kept for later
    if wel.sent and (on == wel.on or now - wel.sent < M.WELCOME_GAP) then return end
    local W = ns.Wire
    if not (W and W.Send) then return end
    local body = ("M|n|do:%s|%s|%s|0||"):format(w.kind == "joined" and "joined" or "welcome", Fields(w.by), MyClass())
    local gch = GroupChannel()
    if gch then W.Send(C.PROTO .. "|" .. body, gch, nil, W.NORMAL, nil, "MN") end
    if cfg.share and Get(IsInGuild) then W.Send(C.PROTO .. "|" .. body, "GUILD", nil, W.NORMAL, nil, "MN") end
    for _, c in ipairs(M.WelcomeAllies()) do ns.AlliesSync.Mug(c.p, c.name, body) end
    wel.sent, wel.on, w.n, w.last = now, on, (w.n or 0) + 1, time()
end

-- a welcome mug landed (Land): the waiting is over
function M.Welcomed(from)
    local w = M.Welcome()
    if w and not w.done then w.done, w.how = time(), Clean(from and from.name or "?") end
end

---------------------------------------------------------------------------
-- Wiring
---------------------------------------------------------------------------
local ticking, lastTick, sinceScan = false, nil, 0
-- Kill streaks (3.10.2). Read from Warpath's own streak (ns.session.streak:
-- enemy players it saw you kill, outside instances), which a /reload or a
-- login restores from the campaign. So the first look only notes where it
-- stands and never fires (no old news), and a step is told when the count
-- climbs past it. Held until you're out of combat; a fight that climbs past
-- two steps tells only the highest.
M.STREAK_STEPS = { 5, 10, 15, 20 }   -- then every 10 after 20
local function StreakStep(lo, hi)
    -- the highest step above lo and up to hi, or nil
    local top
    for _, n in ipairs(M.STREAK_STEPS) do if n > lo and n <= hi then top = n end end
    local k = math.floor(hi / 10) * 10
    if k > 20 and k > lo then top = k end
    return top
end
M.StreakStep = StreakStep
local streakSeen, streakHeld
function M.StreakResetForTest() streakSeen, streakHeld = nil, nil end   -- as after a /reload
function M.StreakTick()
    local s = ns.session
    local n = s and Num(s.streak)
    if not n then return end
    if streakSeen == nil or n < streakSeen then streakSeen = n return end   -- first look, or a death / new campaign
    local step = n > streakSeen and StreakStep(streakSeen, n)
    streakSeen = n
    if step and (not streakHeld or step > streakHeld) then streakHeld = step end
    if streakHeld and not InCombat() then
        local name = ns.Phrases and ns.Phrases.StreakName and ns.Phrases.StreakName(streakHeld)
        if name then Did("streak", name, streakHeld) end
        streakHeld = nil
    end
end

local function TickNow()
    local now = GetTime()
    local dt = lastTick and now - lastTick or 0
    lastTick = now
    if not store or dt <= 0 or dt > 5 then return end
    pcall(Together, dt)
    sinceScan = sinceScan + dt
    if sinceScan >= M.SCAN then sinceScan = 0 pcall(Scan) end
    if fell and fell.up then
        local p = fell.who
        local cur = p and InGroup(p.name)
        if cur and not Get(UnitIsDeadOrGhost, cur.unit) then M.Moment("fell", cur) fell = nil
        elseif not cur then fell = nil end
    end
    if fell and GetTime() - fell.at > 300 then fell = nil end
    -- first flight, first ride, first time in a capital
    if Get(UnitOnTaxi, "player") then First("flight") end
    local life = ns.db and ns.db.life
    if type(life) == "table" and type(life.odd) == "table" and life.odd.mount1 and life.odd.mount1 ~= "0" then First("ride") end
    if type(life) == "table" and type(life.cities) == "table" then
        for map in pairs(life.cities) do
            local info = Get(C_Map.GetMapInfo, map)
            if info and Str(info.name) then First("city", Clean(info.name)) end
        end
    end
    if S.inInstance then session.ran = true end
    pcall(M.MineTick, dt)
    pcall(M.StreakTick)
    pcall(M.HeldTick)
    pcall(M.WaitTick)
    pcall(M.PingGroup)
    -- the combat flag can trail the event that ends a fight: what came between
    -- the two would wait for the next fight
    calm = Waiting() and not InCombat() and calm + dt or 0
    if calm > M.COMBAT_BREATHER + 1 then calm = 0 M.FlushArrive() end
end
local function Tick()
    local ok, err = Held(TickNow)
    if not ok then error(err, 0) end
end

-- One-time quiet migration from pre-3.10.3 first-name keys to full-name keys
-- and quiet seeding of already-equipped gear so upgrading never causes a
-- backlog flood of level-60, epic, fullset, or welcome mugs.
local function MigrateV3()
    if not store or store.v3 then return end
    local oldToFull = {}
    local migratedPairs = {}
    for k, p in pairs(store.pairs) do
        if type(p) == "table" then
            local nk = (Str(p.n) and Key(p.n) ~= "") and Key(p.n) or k
            if nk ~= k then oldToFull[k] = (oldToFull[k] == nil) and nk or false end
            local dst = migratedPairs[nk]
            if not dst then
                migratedPairs[nk] = p
            else
                dst.g = (dst.g or 0) + (p.g or 0)
                dst.r = (dst.r or 0) + (p.r or 0)
                dst.h = math.max(dst.h or 0, p.h or 0)
                dst.f = math.min(dst.f or math.huge, p.f or math.huge)
                if dst.f == math.huge then dst.f = nil end
                dst.l = math.max(dst.l or 0, p.l or 0)
                if dst.l == 0 then dst.l = nil end
                dst.c = dst.c or p.c
                dst.y = dst.y or p.y
                dst.mo = dst.mo or p.mo
                if Str(p.n) and p.n:find(" ", 1, true) then dst.n = Show(p.n) end
            end
        end
    end
    store.pairs = migratedPairs
    -- Migrate unambiguous lv keys to full-name keys (retaining old keys only if unresolved)
    local migratedLv = {}
    for k, lv in pairs(store.lv) do
        local mapped = oldToFull[k]
        local nk = (type(mapped) == "string" and mapped ~= "") and mapped or k
        migratedLv[nk] = math.max(migratedLv[nk] or 0, tonumber(lv) or 0)
    end
    store.lv = migratedLv
    -- Copy already-welcomed accounts into account-wide WarpathGlobal.mugWelc
    local g = ns.gdb
    if type(g) == "table" then
        g.mugWelc = type(g.mugWelc) == "table" and g.mugWelc or {}
        for k, t in pairs(store.firsts) do
            local wk = type(k) == "string" and k:match("^welc:(.+)$")
            if wk then
                local mapped = oldToFull[wk]
                local nk = (type(mapped) == "string" and mapped ~= "") and mapped or wk
                g.mugWelc[nk] = g.mugWelc[nk] or t
            end
        end
    end
    -- Retire ambiguous first-name-only db.mugs.wp entries (e.g. "the"); live
    -- Warpath 3.10+ peers repopulate WarpathGlobal.mugPeers cleanly.
    store.wp = {}
    -- Quietly seed gear already worn so level 60s never flood epics / fullset
    pcall(M.Gear, true)
    store.v3 = time()
end

-- Seed everyone already in your party/raid at login or /reload so joining a
-- session already grouped never floods "joins you", reunions, or level-60 offers.
local function SeedGroup()
    if not store then return end
    for _, p in ipairs(Units()) do
        metToday[p.key] = true
        local lv = Num(Get(UnitLevel, p.unit))
        if lv and lv >= 10 then
            session.lv[p.key] = math.max(session.lv[p.key] or 0, lv)
            if (store.lv[p.key] or 0) < lv then store.lv[p.key] = lv end
        end
    end
end

ns.OnBind(function()
    db, cfg = ns.db, ns.cfg
    local ok, m = pcall(Store)
    store = ok and m or nil
    -- Wait for PLAYER_LOGIN (when ns.myName / ns.myFull exist) before running
    -- migrations, seeding, scans, or the 1 s ticker. ADDON_LOADED calls Rebind
    -- before player identity, money, or level are ready.
    if not (store and (ns.myName or ns.myFull)) then return end
    seen, lastTick, sinceScan = nil, nil, 0
    pcall(MigrateV3)
    -- who you were last with, before this session's ticks move it on
    lastSeen = {}
    local life = db and db.life
    if type(life) == "table" and type(life.mates) == "table" and ns.Life and ns.Life.UnpackMate then
        for name, s in pairs(life.mates) do
            local mm = ns.Life.UnpackMate(s)
            if mm and mm.l and mm.l > 0 then
                local r = ResolveName(name)
                if r and r:find(" ", 1, true) then lastSeen[Key(r)] = math.max(lastSeen[Key(r)] or 0, mm.l) end
            end
        end
    end
    pcall(SeedGroup)
    pcall(SyncGlobal)
    pcall(M.Bound)
    pcall(Scan)
    Hook()
    if not ticking and C_Timer and C_Timer.NewTicker then
        ticking = true
        C_Timer.NewTicker(1, Tick)
    end
end)

function M.Reset()
    session = { n = 0, last = -1e9, pair = {}, no = {}, muted = {}, fired = {}, lv = {}, gave = {}, backAt = {},
        inManual = {}, inMoment = {}, manualSent = {}, mugAt = {}, drinkAt = {}, unsaid = {}, withYou = {}, round = {}, backs = {}, party = {} }
    M.session = session
    waiting, groupT, metToday, hks, heard = {}, {}, {}, {}, {}
    arriveQ, flushToken, scanDue = {}, flushToken + 1, nil
    rosterHeld, oldPeers = {}, {}
    pingAt, pingReplyAt, pingSig = -1e9, -1e9, nil
    seen, rez, fell, killer, allySeen = nil, nil, nil, nil, nil
    for k in pairs(M.newGuild) do M.newGuild[k] = nil end
    for k in pairs(open) do open[k] = nil end
    for k in pairs(X) do X[k] = nil end
    for k in pairs(wel) do wel[k] = nil end
    for k in pairs(held) do held[k] = nil end
    for k in pairs(runBlues) do runBlues[k] = nil end
    for k in pairs(drinkDue) do drinkDue[k] = nil end
    X.quiet, X.actN = false, -1
end
