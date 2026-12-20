-- Warpath: Grudge
-- Your grudges, shared by all your characters (gdb.kos, keyed by
-- Name-Realm). A grudge only ever leaves the list when you forgive it:
-- killing one counts it as settled and nothing more.
local ADDON, ns = ...
local C, S = ns.C, ns.S
local MapName, PlayerPos, Print, Sound, FullName, Ago = ns.MapName, ns.PlayerPos, ns.Print, ns.Sound, ns.FullName, ns.Ago
local Foes = ns.Foes

local db, gdb, cfg
ns.OnBind(function() db, gdb, cfg = ns.db, ns.gdb, ns.cfg end)

local Grudge = {}
local alerted = {}      -- full -> GetTime() of the last sighting alert
local live = {}         -- full -> { full, short, class, mapID, x, y, t } recent sightings, for the map
local forgiven = {}     -- Plain(full) -> { full, record, at } session restore buffer

local function DeepCopy(v)
    if type(v) ~= "table" then return v end
    local out = {}
    for k, x in pairs(v) do out[k] = DeepCopy(x) end
    return out
end

local function Short(full) return (full:gsub("%-.*$", "")) end
Grudge.Short = Short

-- The same player comes in several spellings: the game's units say
-- "Savage-Druiduser", a typed name was stored as "Xaryu Forever-" (so a
-- sighting never matched it), chat says "Xaryu Forever", and a realm id can
-- follow. One form to compare by: "xaryu forever". Saved keys stay as they are.
local plain = {}        -- any spelling -> that form
local function Plain(full)
    local p = plain[full]
    if not p then
        p = (ns.DisplayName(full) or full):lower()
        plain[full] = p
    end
    return p
end
Grudge.Plain = Plain

-- The entry of t under any spelling of the name; the stored key and value.
local function Lookup(t, full)
    if not full or not t then return end
    if t[full] ~= nil then return full, t[full] end
    local p = Plain(full)
    for k, v in pairs(t) do
        if Plain(k) == p then return k, v end
    end
end

local function Find(full)
    if gdb then return Lookup(gdb.kos, full) end
end

-- The game's own spelling of a typed name: "Xaryu Forever" -> "Xaryu-Forever".
local function UnitForm(full)
    local first, last = (ns.DisplayName(full) or full):match("^(%S+)%s+(%S+)$")
    return first and (first .. "-" .. last) or full
end

-- 3.5: a grudge was just the time it was added; now it's a record.
function Grudge.Upgrade()
    gdb.kos = gdb.kos or {}
    gdb.killers = gdb.killers or {}
    gdb.offers = gdb.offers or {}
    for k, v in pairs(gdb.kos) do
        if type(v) ~= "table" then
            gdb.kos[k] = { added = tonumber(v) or time(), kills = 0, deaths = 0, settled = 0, log = {} }
        end
        local r = gdb.kos[k]
        r.kills, r.deaths, r.settled, r.log = r.kills or 0, r.deaths or 0, r.settled or 0, r.log or {}
    end
end

local function Log(r, kind, mapID, t)
    r.log[#r.log + 1] = { t = t or time(), k = kind, z = mapID }
    while #r.log > C.GRUDGE_LOG do table.remove(r.log, 1) end
end

-- "killed you 4 times · settled once"
function Grudge.History(r)
    local parts = {}
    if r.deaths > 0 then parts[#parts + 1] = "killed you " .. (r.deaths == 1 and "once" or (r.deaths .. " times")) end
    if r.settled > 0 then parts[#parts + 1] = "settled " .. (r.settled == 1 and "once" or (r.settled .. " times")) end
    return table.concat(parts, " \194\183 ")
end

-- 3.10.2 (Joe 00:51Z Dec 20): a grudge sighted is the centre band, hostile
-- red: the name and zone, then how it stands; with "Announce on screen" off,
-- the old chat line (chat).
local function Sighted(key, mapID, note, chat)
    local O = ns.Overlay
    local bits = { ns.DisplayName(key) }
    if mapID then bits[#bits + 1] = MapName(mapID) end
    if note then bits[#bits + 1] = note end
    local sub = table.concat(bits, "  \194\183  ")
    O.Say(O.Tone({ title = "GRUDGE SIGHTED", sub = sub, small = true, hold = O.ReadHold(sub) }, O.HOSTILE), chat)
end

function Grudge.Get(full) local _, r = Find(full) return r end
function Grudge.Key(full) return (Find(full)) end

-- All grudges as a list: { full, r }.
function Grudge.List()
    local list = {}
    for full, r in pairs(gdb.kos) do list[#list + 1] = { full = full, r = r } end
    return list
end

function Grudge.Count()
    local n = 0
    for _ in pairs(gdb.kos) do n = n + 1 end
    return n
end

-- Something changed: marks on nameplates and the target frame, the map, the book.
function Grudge.Changed()
    S.dirty = true
    Grudge.RefreshMarks()
    if ns.Chronicle and ns.Chronicle.Refresh then ns.Chronicle.Refresh() end
end

-- how: nil (by you) or "auto". Returns the record.
function Grudge.Add(full, class, how)
    local key, r = Find(full)
    if r then
        Print("you already hold a grudge against " .. ns.DisplayName(key) .. ".")
        return r
    end
    local saved = forgiven[Plain(full)]
    if saved then
        forgiven[Plain(full)] = nil
        Grudge.TakeOffer(full)
        gdb.kos[saved.full] = DeepCopy(saved.record)
        Print(("Restored your grudge against %s (history kept)."):format(ns.DisplayName(saved.full)))
        Grudge.Changed()
        return gdb.kos[saved.full]
    end
    full = UnitForm(full)
    local offer = Grudge.TakeOffer(full)
    local seen = Grudge.Company(full)
    class = class or (offer and offer.class) or (seen and seen.class)
    if type(class) ~= "string" then class = type(Foes.known[full]) == "string" and Foes.known[full] or nil end
    local info = Foes.info[full] or seen or {}
    local _, kills = Lookup(db.victims, full)
    local _, deaths = Lookup(gdb.killers, full)
    r = { added = time(), class = class, lv = info.lv, ra = info.ra, gu = info.gu,
        kills = kills or 0, deaths = deaths or 0, settled = 0, log = {}, auto = how == "auto" or nil }
    -- 3.9.0 (Joe, 2026-12-17): a name the game can't place, typed while the
    -- Grudges page is open, goes on the tab you're reading
    r.side = Grudge.IsOwn(full) and Grudge.MySide() or offer and ns.faction.foe or Grudge.SideOfRace(info.ra)
        or (Grudge.TabSide and Grudge.TabSide())
    r.why = Grudge.Reason(full, r, offer)
    gdb.kos[full] = r
    -- the death that made the offer is the grudge's first encounter (test13 G1)
    if offer and offer.t then Log(r, "d", offer.z, offer.t) end
    Log(r, how == "auto" and "a" or "g")
    local why = Grudge.Why(r)
    Print(("%s %s%s|r.%s You'll be told when you see them.")
        :format(how == "auto" and "grudge added automatically against" or "you now hold a grudge against", C.GOLD,
            ns.DisplayName(full), why and (" " .. why) or ""))
    Grudge.Changed()
    return r
end

function Grudge.Forgive(full)
    local key = Find(full)
    if not key then
        Print("no grudge against " .. ns.DisplayName(full) .. " to forgive.")
        return
    end
    forgiven[Plain(key)] = { full = key, record = DeepCopy(gdb.kos[key]), at = GetTime and GetTime() or 0 }
    gdb.kos[key] = nil
    live[key] = nil
    Print(("You forgive %s. Click the skull again (or /warpath grudge %s) to restore their record."):format(
        ns.DisplayName(key), ns.DisplayName(key)))
    Grudge.Changed()
end

function Grudge.WasForgiven(full)
    return full and forgiven[Plain(full)] ~= nil or false
end

function Grudge.SetNote(full, note)
    local _, r = Find(full)
    if not r then return end
    note = note and note:gsub("^%s+", ""):gsub("%s+$", "") or ""
    r.note = note ~= "" and note:sub(1, 120) or nil
end

---------------------------------------------------------------------------
-- What happens in the world
---------------------------------------------------------------------------

function Grudge.OnSighted(full, short, class)
    local key, r = Find(full)
    if not r then return end
    r.side = ns.faction.foe ~= "Neutral" and ns.faction.foe or r.side    -- the game says they're an enemy, whatever we thought
    if class and not r.class then r.class = class end
    local info = Foes.info[full]
    if info then r.lv, r.ra, r.gu = info.lv or r.lv, info.ra or r.ra, info.gu or r.gu end
    local mapID, x, y = PlayerPos()
    local now = time()
    if mapID then
        r.seen = { t = now, z = mapID, x = x, y = y }
        live[key] = { full = key, short = short or Short(key), class = r.class, mapID = mapID, x = x, y = y, t = now }
        S.dirty = true
        if ns.GrudgeSight then ns.GrudgeSight.Show(key, { class = r.class, t = now, place = ns.GrudgeSight.Place() }) end
    end
    local last = r.log[#r.log]
    if not (last and last.k == "s" and now - last.t < 600) then Log(r, "s", mapID) end
    local g = cfg.grudge
    if g.alert and (not alerted[key] or GetTime() - alerted[key] > (g.again or 1) * 60) then
        alerted[key] = GetTime()
        local hist = Grudge.History(r)
        Sighted(key, mapID, hist ~= "" and hist or nil,
            "Grudge sighted: " .. ns.DisplayName(key) .. (mapID and (" \226\128\148 " .. MapName(mapID)) or "")
            .. (hist ~= "" and (" \194\183 " .. hist) or ""))
        Sound("READY_CHECK", 8960)
    end
end

-- Your own side, seen on a target, a mouseover or a nameplate: the same
-- banner and sound as an enemy (Joe, 2026-12-15), but a friend stands about
-- in town, so "Again after" counts from when they were last seen, not last
-- told. The game says nothing while nobody points at them and friendly
-- nameplates are off, so if you're still where you last saw them, it takes
-- ten minutes before it counts as a new meeting. No map crest.
local around = {}       -- key -> { at, map, x, y }: the last time one was seen or grouped
local HERE_YARDS, HERE_TIME = 60, 600

local function Moved(a, mapID, x, y)
    if not a.map or not mapID then return false end
    if a.map ~= mapID then return true end
    local ax, ay = ns.WorldXY(a.map, a.x, a.y)
    local bx, by = ns.WorldXY(mapID, x, y)
    if ax and bx then return (ax - bx) ^ 2 + (ay - by) ^ 2 > HERE_YARDS * HERE_YARDS end
    return (a.x - x) ^ 2 + (a.y - y) ^ 2 > 0.02 * 0.02
end

-- Notes them as here now; true if they were already around.
local function StillAround(key)
    local a, now = around[key], GetTime()
    local mapID, x, y = PlayerPos()
    around[key] = { at = now, map = mapID, x = x, y = y }
    if not a then return false end
    local again = (cfg.grudge.again or 1) * 60
    if not Moved(a, mapID, x, y) then again = math.max(again, HERE_TIME) end
    return now - a.at <= again
end

local grouped = {}      -- Plain name -> their full name: in the group now, so an arrival is told once

function Grudge.OnFriend(full, class)
    local key, r = Find(full)
    if not r then return end
    r.side = Grudge.MySide() or r.side
    if class and not r.class then r.class = class end
    local info = Foes.info[full]
    if info then r.lv, r.ra, r.gu = info.lv or r.lv, info.ra or r.ra, info.gu or r.gu end
    local mapID, x, y = PlayerPos()
    if mapID then r.seen = { t = time(), z = mapID, x = x, y = y } end
    if mapID and ns.GrudgeSight then ns.GrudgeSight.Show(key, { class = r.class, place = ns.GrudgeSight.Place(), own = true }) end
    if StillAround(key) or grouped[Plain(full)] then return end
    local last = r.log[#r.log]
    if not (last and last.k == "s" and time() - last.t < 600) then Log(r, "s", mapID) end
    if cfg.grudge.alert then
        Sighted(key, mapID, "your own side",
            "Grudge sighted: " .. ns.DisplayName(key) .. (mapID and (" \226\128\148 " .. MapName(mapID)) or "")
            .. " \194\183 your own side")
        Sound("READY_CHECK", 8960)
    end
end

-- Any unit the game shows: is it a grudge on your own side?
function Grudge.SeeFriend(unit)
    local full = Foes.Safe(UnitIsPlayer, unit) and FullName(unit)
    if not full or not Find(full) or not Grudge.OwnSide(unit) then return false end
    local ok, _, class = pcall(UnitClass, unit)
    Foes.Note(unit, full)
    Grudge.OnFriend(full, ok and type(class) == "string" and not ns.Secret(class) and class or nil)
    return true
end

-- Every few seconds: whoever is still in view is still around (no event says so).
function Grudge.Watch()
    if S.inInstance or not S.ready or not next(gdb.kos) then return end
    Grudge.SeeFriend("target")
    Grudge.SeeFriend("mouseover")
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if not ok or type(plates) ~= "table" then return end
    for _, plate in ipairs(plates) do
        local unit = plate.namePlateUnitToken or (type(plate.UnitFrame) == "table" and plate.UnitFrame.unit)
        if unit then Grudge.SeeFriend(unit) end
    end
end

-- silent: the kill's own line already says so (3.7: one line per kill).
function Grudge.OnKill(full, mapID, silent)
    local key, r = Find(full)
    if not r then return end
    r.kills, r.settled = r.kills + 1, r.settled + 1
    Log(r, "k", mapID)
    if not silent then
        Print(("grudge against %s settled%s."):format(ns.DisplayName(key),
            r.settled > 1 and (" (" .. r.settled .. " times now)") or ""))
    end
    Grudge.Changed()
end

-- One enemy's share of your death: counted, logged on a grudge you hold, or
-- offered (waiting at the front of gdb.offers). The offer, when one was made.
local function Fell(full, class, mapID, streak, with, g)
    local kkey, n = Lookup(gdb.killers, full)
    n = (n or 0) + 1
    gdb.killers[kkey or full] = n
    local key, r = Find(full)
    if r then
        r.deaths = r.deaths + 1
        if class and not r.class then r.class = class end
        local info = Foes.info[full]
        if info then r.lv, r.ra, r.gu = info.lv or r.lv, info.ra or r.ra, info.gu or r.gu end
        Log(r, "d", mapID)
        return
    end
    local g_ = cfg.grudge
    if g_.auto == "off" then return end
    local my = Foes.Safe(UnitLevel, "player")
    local offer = { full = full, class = class, t = time(), z = mapID, n = n, streak = streak and streak >= 3 and streak or nil,
        lv = (Foes.info[full] or {}).lv, my = type(my) == "number" and my > 0 and my or nil,
        g = g, with = with }
    if n < (g_.after or 1) then return end
    Grudge.TakeOffer(full)      -- a newer death replaces the older offer
    table.insert(gdb.offers, 1, offer)
    while #gdb.offers > C.GRUDGE_OFFERS do table.remove(gdb.offers) end
    if g_.auto == "add" then
        Grudge.Add(full, class, "auto")
        return
    end
    return offer
end

-- killer: the enemy you were fighting when you fell (full name), if known.
-- others (3.9.0): the rest who were on you, { full, class } each
-- (Foes.Assailants); each shares the death and is offered with the killer.
function Grudge.OnDeath(full, class, mapID, streak, others)
    if not full then return end
    local all = { { full = full, class = class } }
    for _, e in ipairs(others or {}) do all[#all + 1] = { full = e.full, class = e.class } end
    -- one death: its offers answered together on the war table
    local g = #all > 1 and (time() .. ":" .. Plain(full)) or nil
    local made = {}
    for i = #all, 1, -1 do      -- the killer last, so their offer is in front
        local with
        if g then
            with = {}
            for j, e in ipairs(all) do
                if j ~= i then with[#with + 1] = { full = e.full, class = e.class } end
            end
        end
        local o = Fell(all[i].full, all[i].class, mapID, streak, with, g)
        if o then table.insert(made, 1, o) end
    end
    Grudge.Changed()
    local o = made[1]
    if not o then return end
    Print(("%s Answer on the war table, or type %s/warpath grudge|r, to hold %s.")
        :format(Grudge.Why({ why = Grudge.Reason(o.full, { deaths = o.n }, o), deaths = o.n }, ns.DisplayName(o.full)),
            C.GOLD, #made > 1 and "grudges" or "a grudge"))
end

-- The offers made for the same death as o, o's first, in the order they wait.
function Grudge.Together(o, list)
    if not o.g then return { o } end
    local group = {}
    for _, x in ipairs(list or Grudge.Offers()) do
        if x.g == o.g then group[#group + 1] = x end
    end
    return group
end

---------------------------------------------------------------------------
-- Offers: enemies who killed you and whom you hold nothing against yet.
-- Saved (gdb.offers, newest first), so one waits until you take it or let
-- it go; until 3.8.6 it was one chat line, good for ten minutes.
---------------------------------------------------------------------------

function Grudge.TakeOffer(full)
    local p = Plain(full)
    for i, o in ipairs(gdb.offers) do
        if Plain(o.full) == p then return table.remove(gdb.offers, i) end
    end
end

-- Let one go: not offered again until they kill you again.
function Grudge.Decline(full)
    if Grudge.TakeOffer(full) then Grudge.Changed() end
end

-- What's waiting, newest first.
function Grudge.Offers()
    local list = {}
    if cfg.grudge.auto == "offer" then
        for _, o in ipairs(gdb.offers) do
            if not Find(o.full) then list[#list + 1] = o end
        end
    end
    return list
end

function Grudge.Pending() return Grudge.Offers()[1] end

---------------------------------------------------------------------------
-- Your own side: who you were grouped with, what they won, who beat you in
-- a duel. Memory only, for the reason a grudge starts with.
---------------------------------------------------------------------------

local company = {}      -- Plain name -> { full, class, lv, ra, gu, t, place, inside, won = { item, choice }, duel }

function Grudge.Company(full)
    local e = company[Plain(full)]
    if e and time() - e.t <= C.GRUDGE_COMPANY then return e end
end

local function Meet(full)
    local e = company[Plain(full)]
    if not e then
        e = { full = full }
        company[Plain(full)] = e
    end
    e.t = time()
    return e
end

-- The faction a grudge belongs to is saved by name (r.side), never as "my
-- own": the list is shared by all your characters, who may be on both sides.
function Grudge.MySide()
    local side = Foes.Safe(UnitFactionGroup, "player")
    return side ~= "Neutral" and side or nil
end

local RACES = { Human = "Alliance", Dwarf = "Alliance", ["Night Elf"] = "Alliance", Gnome = "Alliance",
    Orc = "Horde", Undead = "Horde", Scourge = "Horde", Tauren = "Horde", Troll = "Horde" }
function Grudge.SideOfRace(race) return race and RACES[race] end

-- "Horde" or "Alliance". A name nobody has met yet counts as an enemy, as
-- every grudge did before; the first meeting corrects it.
function Grudge.Side(r)
    return r.side or Grudge.SideOfRace(r.ra) or ns.faction.foe
end

function Grudge.Own(r) return Grudge.Side(r) == Grudge.MySide() end

-- Same faction as you: by the unit if we have one, by having grouped or duelled.
function Grudge.IsOwn(full)
    if Grudge.Company(full) then return true end
    local unit = "target"
    local t = Foes.Safe(UnitExists, unit) and FullName(unit)
    if not t or Plain(t) ~= Plain(full) then return false end
    return Grudge.OwnSide(unit)
end

-- A duel makes a friend attackable, so this asks the faction, not "can I hit them".
function Grudge.OwnSide(unit)
    local theirs = Foes.Safe(UnitFactionGroup, unit)
    return theirs ~= nil and theirs == Foes.Safe(UnitFactionGroup, "player")
end

-- The group changed, or you walked into an instance with it.
function Grudge.OnGroup()
    local n = GetNumGroupMembers and Foes.Safe(GetNumGroupMembers) or 0
    local raid = IsInRaid and Foes.Safe(IsInRaid)
    local now = {}
    local place = Foes.Safe(GetRealZoneText or GetZoneText)
    for i = 1, raid and n or n - 1 do
        local unit = (raid and "raid" or "party") .. i
        local full = Foes.Safe(UnitExists, unit) and not Foes.Safe(UnitIsUnit, unit, "player") and FullName(unit)
        if full then
            local p = Plain(full)
            now[p] = full
            local e = Meet(full)
            local ok, _, class = pcall(UnitClass, unit)
            if ok and type(class) == "string" and not ns.Secret(class) then e.class = class end
            Foes.Note(unit, full)
            local info = Foes.info[full] or {}
            e.lv, e.ra, e.gu = info.lv, info.ra, info.gu
            if type(place) == "string" and place ~= "" then
                if S.inInstance or not e.inside then e.place, e.inside = place, S.inInstance or nil end
            end
            local key, r = Find(full)
            if r and not grouped[p] then Grudge.OnJoined(key, r) end
        end
    end
    -- someone who just left is still around, not a new sighting
    for p, full in pairs(grouped) do
        local key = not now[p] and Find(full)
        if key then StillAround(key) end
    end
    grouped = now
end

function Grudge.OnJoined(key, r)
    r.side = Grudge.MySide()
    local seen = StillAround(key)
    local last = r.log[#r.log]
    if not (last and last.k == "p" and time() - last.t < 600) then Log(r, "p", (PlayerPos())) end
    if cfg.grudge.alert then
        local name, why = ns.DisplayName(key), Grudge.Told(r)
        Print(("%s%s|r is in your group. You hold a grudge against them%s"):format(C.GOLD, name, why and (": " .. why) or "."))
        if not seen then        -- a sighting just now already sounded
            if cfg.announce then
                local O = ns.Overlay
                O.Show(O.Tone({ title = "GRUDGE IN YOUR GROUP", sub = name, small = true, hold = O.ReadHold(name) }, O.HOSTILE))
            end
            Sound("READY_CHECK", 8960)
        end
    end
    Grudge.Changed()
end

-- The client's own wording as a pattern, its names and numbers captured
-- ("%s won: %s"). Nil when this client hasn't the string.
local function Pattern(fmt)
    if type(fmt) ~= "string" or fmt == "" then return end
    fmt = fmt:gsub("|HlootHistory:.-|h.-|h:?%s*", "")
    fmt = fmt:gsub("[%^%$%(%)%.%[%]%*%+%-%?]", "%%%0")
    fmt = fmt:gsub("%%%%?%d*%%?%$?s", "(.-)"):gsub("%%%%?%d*%%?%$?d", "(%%d+)")
    return "^" .. fmt .. "$"
end

local WON = { { "LOOT_ROLL_WON_NO_SPAM_NEED", "Need" }, { "LOOT_ROLL_WON_NO_SPAM_GREED", "Greed" }, { "LOOT_ROLL_WON" } }
local wonPat

-- "Garroshi won: [Robe]": remembered, newest only.
function Grudge.OnLoot(text)
    if type(text) ~= "string" or ns.Secret(text) then return end
    if not wonPat then
        wonPat = {}
        for _, w in ipairs(WON) do
            local p = Pattern(_G[w[1]])
            if p then wonPat[#wonPat + 1] = { p, w[2] } end
        end
    end
    local bare = text:gsub("|HlootHistory:[^|]*|h.-|h:?%s*", "")
    local item = bare:match("|Hitem:.-|h(%[.-%])|h")
    if not item then return end
    for _, w in ipairs(wonPat) do
        for _, cap in ipairs({ bare:match(w[1]) }) do
            local who = not cap:find("|Hitem:", 1, true) and cap:gsub("|Hplayer:.-|h%[?(.-)%]?|h", "%1")
            local e = who and company[Plain(who)]
            if e then
                e.t, e.won = time(), { item = item, choice = w[2] }
                return
            end
        end
    end
end

local duelPat

-- "Bob Smith has defeated You in a duel" (the game prints both names).
function Grudge.OnSystem(text)
    if type(text) ~= "string" or ns.Secret(text) then return end
    duelPat = duelPat or Pattern(DUEL_WINNER_KNOCKOUT) or false
    if not duelPat then return end
    local winner, loser = text:match(duelPat)
    if not loser then return end
    local me = Plain(ns.myFull or "")
    if Plain(loser) == me or loser == ns.myName then Meet(UnitForm(winner)).duel = true end
end

---------------------------------------------------------------------------
-- Why: what Warpath knew when the grudge was made. Kept as facts (r.why)
-- and worded here; a note of yours is said instead (Grudge.Told).
---------------------------------------------------------------------------

-- k: "kill" (they killed you), "won" (loot), "duel", "group", or nil: nothing known.
function Grudge.Reason(full, r, offer)
    if offer then
        return { k = "kill", t = offer.t, z = offer.z, lv = offer.lv, my = offer.my, streak = offer.streak,
            with = offer.with }
    end
    local e = Grudge.Company(full)
    if e then
        local w = { k = e.won and "won" or e.duel and "duel" or "group", t = e.t, place = e.place }
        if e.won then w.item, w.choice = e.won.item, e.won.choice end
        return w
    end
    -- killed by them before: the last death on this character's map that names them
    if (r.deaths or 0) > 0 then
        local best
        for mapID, z in pairs(db.maps) do
            for _, m in ipairs(z.marks or {}) do
                if m[4] == "death" and m.kf and Plain(m.kf) == Plain(full) and (not best or m[3] > best.t) then
                    best = { k = "kill", t = m[3], z = mapID, lv = m.lv, my = m.my }
                end
            end
        end
        return best or { k = "kill" }
    end
end

-- The reason in words, or nil. who: their name in front ("Radax Luxar
-- killed you..."), else it starts with the verb ("Killed you...").
function Grudge.Why(r, who)
    local w = r.why
    if not w then return end
    local s
    local place = w.place or (w.z and MapName(w.z))
    local at = place and (" in " .. place) or ""
    if w.k == "kill" then
        s = "killed you" .. at
        if w.with and #w.with > 0 then      -- 3.9.0: "with Vexalla and Grimgor"
            local names = {}
            for _, e in ipairs(w.with) do names[#names + 1] = ns.DisplayName(e.full) end
            local last = table.remove(names)
            s = s .. " with " .. (#names > 0 and (table.concat(names, ", ") .. " and ") or "") .. last
        end
        if (r.deaths or 0) > 1 then s = s .. ", " .. r.deaths .. " times now" end
        if w.streak then s = s .. ", ending a streak of " .. w.streak end
        if w.lv == -1 then s = s .. ", far above your level"
        elseif w.lv and w.my and w.lv - w.my >= 5 then s = s .. ", " .. (w.lv - w.my) .. " levels above you" end
    elseif w.k == "won" then
        s = "won " .. (w.item or "loot") .. (w.choice and (" on " .. w.choice) or "") .. at
    elseif w.k == "duel" then
        s = "beat you in a duel"
    elseif w.k == "group" then
        s = "was in your group" .. at
    else
        return
    end
    return (who and (who .. " " .. s) or (s:gsub("^%l", string.upper))) .. "."
end

-- What to say about them: your note if you wrote one, else what Warpath knows.
function Grudge.Told(r)
    if r.note and r.note ~= "" then return r.note end
    return Grudge.Why(r)
end

-- Recent grudge sightings, for the map.
function Grudge.Live()
    local list, now = {}, time()
    for key, e in pairs(live) do
        if now - e.t > C.GRUDGE_SEEN or not gdb.kos[key] then live[key] = nil else list[#list + 1] = e end
    end
    return list
end

---------------------------------------------------------------------------
-- A small skull on grudges' nameplates and on the target frame
---------------------------------------------------------------------------

local function Mark(holder, anchor, size)
    local t = holder.WarpathGrudgeMark
    if not t then
        t = holder:CreateTexture(nil, "OVERLAY")
        t:SetTexture(C.TEX_SKULL)
        holder.WarpathGrudgeMark = t
    end
    t:SetSize(size, size)
    t:ClearAllPoints()
    if anchor ~= holder then
        t:SetPoint("RIGHT", anchor, "LEFT", -2, 0)
    else
        t:SetPoint("BOTTOM", holder, "TOP", 0, -2)
    end
    t:Show()
end

local function Unmark(holder)
    if holder and holder.WarpathGrudgeMark then holder.WarpathGrudgeMark:Hide() end
end

function Grudge.OnPlate(unit, shown)
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end
    if not shown or not cfg.grudge.plates or S.inInstance then Unmark(plate) return end
    local full = FullName(unit)
    if full and Find(full) then
        local uf = type(plate.UnitFrame) == "table" and plate.UnitFrame or nil
        local name = uf and (uf.name or uf.Name)
        if type(name) ~= "table" then name = nil end
        pcall(Mark, plate, name or plate, 16)
    else
        Unmark(plate)
    end
end

local function TargetHolder()
    local tf = TargetFrame
    if not tf then return end
    local portrait = TargetFramePortrait
        or (tf.TargetFrameContainer and tf.TargetFrameContainer.Portrait) or tf.portrait
    return tf, portrait
end

function Grudge.OnTarget()
    if ns.GrudgeButtonRefresh then ns.GrudgeButtonRefresh() end
    local tf, portrait = TargetHolder()
    if not tf then return end
    local full = cfg.grudge.plates and not S.inInstance and FullName("target")
    if full and Find(full) then
        pcall(function()
            local t = tf.WarpathGrudgeMark
            if not t then
                t = tf:CreateTexture(nil, "OVERLAY", nil, 7)
                t:SetTexture(C.TEX_SKULL)
                tf.WarpathGrudgeMark = t
            end
            t:SetSize(22, 22)
            t:ClearAllPoints()
            t:SetPoint("BOTTOMLEFT", portrait or tf, "BOTTOMLEFT", -2, -2)
            t:Show()
        end)
    else
        Unmark(tf)
    end
end

function Grudge.RefreshMarks()
    if ns.GrudgeButtonRefresh then ns.GrudgeButtonRefresh() end
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if ok and type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local uf = type(plate.UnitFrame) == "table" and plate.UnitFrame or nil
            local unit = plate.namePlateUnitToken or (uf and uf.unit)
            if unit then Grudge.OnPlate(unit, true) end
        end
    end
    Grudge.OnTarget()
end

ns.Grudge = Grudge
