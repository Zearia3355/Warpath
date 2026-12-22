-- Warpath: Battle
-- Battleground matches (3.9.0): what a match leaves behind, recorded from
-- what the 3.8.6 probes proved this client lets an addon read inside
-- (docs/design/battlegrounds-probe.md):
--
--   * the battleground's own messages, readable in fights and naming the
--     player as "First Last" ("Lethality Starunner claims the mine!",
--     "has assaulted", "has defended", "The Horde has taken the farm!")
--   * the subzone, always (each Arathi base is a subzone); never the position
--   * the score widget (a DoubleStatusBar: left the Alliance, right the Horde)
--   * at the end, the winner, the match's length and every scoreboard row in
--     full; mid-match the figures are hidden, so nothing is read then
--   * reputation outside, before and after
--
-- People are kept by name (your whole side as `team`); whether one is a
-- guildmate or a friend is decided when they're shown.
--
-- Every battleground's match is recorded (result, your row, its columns,
-- company, reputation), so its page has history when it ships. Only Arathi
-- Basin keeps figures per place (Battle.PLACES). Nothing here sends a thing
-- (a finished match's summary goes from BattleShare.lua), and nothing is
-- drawn on any map.
--
-- Saved: WarpathGlobal.bgChars[<your "First-Last">], one per character, so
-- the tab's "All characters" can add them up (Claude's call; the Ledger keeps
-- a summary per character for the same reason): matches (the last 50 a
-- battleground), totals (never lowered by trimming), laurels, rep (the last
-- standings read) and live (the match in progress, so a /reload inside
-- carries on). WarpathGlobal.bgFoes: enemies met (old acquaintances).
local ADDON, ns = ...
local Secret = ns.Secret

local db, gdb, faction
ns.OnBind(function() db, gdb, faction = ns.db, ns.gdb, ns.faction end)

local Battle = { VERSION = 1, KEEP = 50, FOES = 1000 }
ns.Battle = Battle

---------------------------------------------------------------------------
-- The battlegrounds
---------------------------------------------------------------------------

-- Built in, so a card never goes missing; the client's list adds to it
-- (Battle.List). inst: the instance's map ID (GetInstanceInfo's 8th);
-- map: its world map; rep: each side's faction. `live`: its page is built.
Battle.FIELDS = {
    { key = "WSG", name = "Warsong Gulch", short = "Warsong", inst = 489, map = 1460, rep = { Alliance = 890, Horde = 889 },
        repName = { Alliance = "Silverwing Sentinels", Horde = "Warsong Outriders" } },
    { key = "AB", name = "Arathi Basin", short = "Arathi", inst = 529, map = 1461, rep = { Alliance = 509, Horde = 510 }, live = true,
        repName = { Alliance = "The League of Arathor", Horde = "The Defilers" } },
    { key = "DI", name = "Darkspear Islands", short = "Darkspear", inst = 2997, rep = { Alliance = 2799, Horde = 2798 },
        repName = { Alliance = "Theramore Expeditionary Force", Horde = "Darkspear Raiders" } },
    { key = "AV", name = "Alterac Valley", short = "Alterac", inst = 30, map = 1459, rep = { Alliance = 730, Horde = 729 },
        repName = { Alliance = "Stormpike Guard", Horde = "Frostwolf Clan" } },
}
-- Your side's faction's name for a battleground (before the client has named it).
function Battle.RepName(bg)
    local f = Battle.BY and Battle.BY[bg]
    return f and f.repName and f.repName[faction == "Alliance" and "Alliance" or "Horde"]
end
local BY = {}
for _, f in ipairs(Battle.FIELDS) do BY[f.key] = f end
Battle.BY = BY

-- Arathi's bases: the word its messages use, where each stands on the
-- battleground's map (fractions; a guess the client's landmarks correct,
-- Battle.LearnPlaces) and its subzone.
Battle.PLACES = {
    AB = {
        { key = "ST", name = "Stables", word = "stable", x = 0.375, y = 0.292 },
        { key = "GM", name = "Gold Mine", word = "mine", x = 0.575, y = 0.312 },
        { key = "BS", name = "Blacksmith", word = "blacksmith", x = 0.466, y = 0.452 },
        { key = "LM", name = "Lumber Mill", word = "lumber", x = 0.402, y = 0.558 },
        { key = "FA", name = "Farm", word = "farm", x = 0.560, y = 0.601 },
    },
}
-- Each base's landmark icon on the game's map (Interface\Minimap\POIIcons,
-- textureIndex as probe3 read them): the base's index + 0 neutral, + 1 the
-- Alliance assaulting, + 2 held by the Alliance, + 3 the Horde assaulting,
-- + 4 held by the Horde.
Battle.POI = { AB = { GM = 16, LM = 21, BS = 26, FA = 31, ST = 36 } }

-- Where a base stands on its map: learned from the game's own landmarks the
-- first time you're inside (WarpathGlobal.bgPlaces), else the built-in guess.
function Battle.PlaceAt(bg, key)
    local learned = gdb and type(gdb.bgPlaces) == "table" and gdb.bgPlaces[bg] and gdb.bgPlaces[bg][key]
    if learned and learned[1] and learned[2] then return learned[1], learned[2], true end
    local p = Battle.PlaceBy(bg, "key", key)
    if p then return p.x, p.y, false end
end

-- AREA_POIS_UPDATED inside a battleground with places: each base's landmark
-- position, kept account-wide.
function Battle.LearnPlaces()
    local bg = Battle.Here and Battle.Here()
    local f = bg and Battle.BY[bg]
    if not (f and f.map and Battle.PLACES[bg] and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap) then return end
    local ok, ids = pcall(C_AreaPoiInfo.GetAreaPOIForMap, f.map)
    if not ok or type(ids) ~= "table" or ns.Secret(ids) then return end
    for _, id in ipairs(ids) do
        local ok2, info = pcall(C_AreaPoiInfo.GetAreaPOIInfo, f.map, id)
        if ok2 and type(info) == "table" and not ns.Secret(info) and type(info.name) == "string" and not ns.Secret(info.name) then
            local p = Battle.PlaceBy(bg, "name", info.name)
            local pos = info.position
            local x, y
            if type(pos) == "table" then
                if pos.GetXY then
                    local ok3, a, b = pcall(pos.GetXY, pos)
                    if ok3 then x, y = a, b end
                end
                x, y = x or pos.x, y or pos.y
            end
            if p and type(x) == "number" and type(y) == "number" and not ns.Secret(x) and x > 0 and y > 0 then
                gdb.bgPlaces = type(gdb.bgPlaces) == "table" and gdb.bgPlaces or {}
                gdb.bgPlaces[bg] = gdb.bgPlaces[bg] or {}
                gdb.bgPlaces[bg][p.key] = { math.floor(x * 10000 + 0.5) / 10000, math.floor(y * 10000 + 0.5) / 10000 }
            end
        end
    end
end

Battle.TURN = 60          -- seconds an Arathi base stays contested before it turns
Battle.GATES = 123        -- the run time, in seconds, when Arathi's gates open (122.6 to 123.8 in Joe's five probed matches)
-- The match's timeline for its replay (3.10): kept on the newest TL_KEEP
-- matches of each battleground, at most TL_MAX entries a match.
Battle.TL_KEEP, Battle.TL_MAX = 5, 800
Battle.ASSAULTED, Battle.DEFENDED = 122, 123   -- Arathi's scoreboard columns (pvpStatID)

local function Places(bg) return Battle.PLACES[bg] end
local function PlaceBy(bg, field, v)
    for _, p in ipairs(Places(bg) or {}) do if p[field] == v then return p end end
end
Battle.PlaceBy = PlaceBy

-- The client's battleground list merged with the built-in one: every
-- battleground it lists, in its order, then any built-in one it didn't.
function Battle.List()
    local out, seen = {}, {}
    local n = 0
    if C_PvP and C_PvP.GetBattlegroundInfo then
        for i = 1, 8 do
            local ok, info = pcall(C_PvP.GetBattlegroundInfo, i)
            if not ok or type(info) ~= "table" or Secret(info) then break end
            n = n + 1
            local hit
            for _, f in ipairs(Battle.FIELDS) do
                if f.inst == info.mapID or (type(info.name) == "string" and info.name == f.name) then hit = f end
            end
            if hit and not seen[hit.key] then out[#out + 1], seen[hit.key] = hit, true end
        end
    end
    for _, f in ipairs(Battle.FIELDS) do if not seen[f.key] then out[#out + 1] = f end end
    return out
end

---------------------------------------------------------------------------
-- Reads (each through pcall; a hidden value reads as nil)
---------------------------------------------------------------------------

local function Safe(fn, ...)
    if not fn then return nil end
    local ok, a, b, c = pcall(fn, ...)
    if not ok or Secret(a) then return nil end
    return a, b, c
end
local function Num(v) if type(v) == "number" and not Secret(v) then return v end end
local function Str(v) if type(v) == "string" and not Secret(v) and v ~= "" then return v end end
local function Now() return Num(GetServerTime and Safe(GetServerTime)) or time() end

local function Key(name)
    if type(name) ~= "string" or Secret(name) then return "" end
    return (name:gsub("%-.*$", ""):gsub("[%s%-]", ""):lower())
end
Battle.Key = Key

local function MyFull() return (ns.Log and ns.Log.MyName and ns.Log.MyName()) or ns.myName end
local function IsMe(name)
    local k = Key(name)
    if k == "" then return false end
    return k == Key(MyFull()) or (ns.IsMe and ns.IsMe(name)) or false
end
Battle.IsMe = IsMe

-- Which battleground this is, or nil outside one.
local function Here()
    local ok, inside, kind = pcall(IsInInstance)
    local ok2, name, itype, _, _, _, _, _, inst = pcall(GetInstanceInfo)
    local pvp = (ok and kind == "pvp" and not Secret(kind)) or (ok2 and itype == "pvp" and not Secret(itype))
    if not pvp then return nil end
    for _, f in ipairs(Battle.FIELDS) do
        if (Num(inst) and inst == f.inst) or Str(name) == f.name then return f.key end
    end
    local map = Num(Safe(C_Map and C_Map.GetBestMapForUnit, "player"))
    for _, f in ipairs(Battle.FIELDS) do if map and f.map == map then return f.key end end
    return "?" .. (Str(name) or tostring(Num(inst) or "unknown"))
end
Battle.Here = Here

local function Side() return faction == "Alliance" and "Alliance" or "Horde" end

local function RepRead(id)
    local d = Safe(C_Reputation and C_Reputation.GetFactionDataByID, id)
    if type(d) ~= "table" then return nil end
    local cur = Num(d.currentStanding)
    if not cur then return nil end
    return { id = id, name = Str(d.name), reaction = Num(d.reaction), cur = cur,
        lo = Num(d.currentReactionThreshold) or 0, hi = Num(d.nextReactionThreshold) or cur, at = time() }
end

-- Your side's faction for a battleground: read now, kept in the store's rep.
function Battle.Rep(bg)
    local f = BY[bg]
    local id = f and f.rep and f.rep[Side()]
    if not id then return nil end
    local r = RepRead(id)
    local b = Battle.Store and Battle.Store()
    if r and b then b.rep[id] = r end
    return r or (b and b.rep[id]), id
end

-- The score widget: { Alliance = n, Horde = n, max = n } or nil.
local function Score()
    local W = C_UIWidgetManager
    if not (W and W.GetDoubleStatusBarWidgetVisualizationInfo) then return nil end
    local ids = {}
    for _, f in ipairs({ "GetTopCenterWidgetSetID" }) do
        local set = Num(Safe(W[f]))
        local list = set and Safe(W.GetAllWidgetsBySetID, set)
        if type(list) == "table" then
            for _, w in ipairs(list) do if type(w) == "table" and Num(w.widgetID) then ids[#ids + 1] = w.widgetID end end
        end
    end
    ids[#ids + 1] = 7467   -- Arathi's on this client (probe3)
    for _, id in ipairs(ids) do
        local info = Safe(W.GetDoubleStatusBarWidgetVisualizationInfo, id)
        if type(info) == "table" then
            local a, h, m = Num(info.leftBarValue), Num(info.rightBarValue), Num(info.leftBarMax)
            if a and h and m and m > 0 then return { Alliance = a, Horde = h, max = m } end
        end
    end
end
Battle.Score = Score

-- Every scoreboard row: { name, side, class, kb, d, hk, dmg, heal, cols }.
local function ScoreRow(r)
    if type(r) ~= "table" or not Str(r.name) then return nil end
    local cols = {}
    if type(r.stats) == "table" and not Secret(r.stats) then
        for _, s in ipairs(r.stats) do
            if type(s) == "table" and Num(s.pvpStatID) and Num(s.pvpStatValue) then cols[s.pvpStatID] = s.pvpStatValue end
        end
    end
    local f = Num(r.faction)
    return { name = r.name, side = f == 0 and "Horde" or f == 1 and "Alliance" or nil,
        class = Str(r.classToken), kb = Num(r.killingBlows), d = Num(r.deaths), hk = Num(r.honorableKills),
        dmg = Num(r.damageDone), heal = Num(r.healingDone), honor = Num(r.honorGained), cols = cols,
        me = IsMe(r.name) or nil }
end

local function Rows()
    local n = Num(Safe(GetNumBattlefieldScores))
    local out = {}
    if not (n and C_PvP and C_PvP.GetScoreInfo) then return out end
    for i = 1, math.min(n, 100) do
        local row = ScoreRow(Safe(C_PvP.GetScoreInfo, i))
        if row then out[#out + 1] = row end
    end
    return out
end

-- Your own row, asked for by your GUID. The list above only holds the side
-- the scoreboard is showing: Joe's first Arathi win (test11) ended with it
-- on the Alliance tab, so his row, and with it his killing blows, damage
-- and healing, wasn't in it (BgProbe read them by GUID: 5, 116,597, 12,249).
local function OwnRow()
    if not (C_PvP and C_PvP.GetScoreInfoByPlayerGuid) then return nil end
    local g = Safe(UnitGUID, "player")
    if not g or Secret(g) then return nil end
    local row = ScoreRow(Safe(C_PvP.GetScoreInfoByPlayerGuid, g))
    if row then row.me = true end
    return row
end
Battle.OwnRow = OwnRow

-- The rows read now, with yours added when the list left it out, and anyone
-- an earlier read had that this one doesn't (the other side, when the
-- scoreboard shows one side): the newer row wins for a name in both.
local function MergeRows(old, new)
    local have, mine = {}, false
    for _, r in ipairs(new) do have[r.name] = true if r.me then mine = true end end
    if not mine then
        local own = OwnRow()
        if own and not have[own.name] then new[#new + 1] = own have[own.name] = true end
    end
    for _, r in ipairs(old or {}) do
        if not have[r.name] then new[#new + 1] = r have[r.name] = true end
    end
    return new
end
Battle.MergeRows = MergeRows
Battle.Rows = Rows

local function Columns()
    local t = Safe(C_PvP and C_PvP.GetMatchPVPStatColumns)
    local out = {}
    if type(t) == "table" then
        for _, c in ipairs(t) do
            if type(c) == "table" and Num(c.pvpStatID) and Str(c.name) then out[c.pvpStatID] = c.name end
        end
    end
    return out
end

-- The match is over: PVP_MATCH_COMPLETE came, or the match state is past
-- the fighting (Enum.PvPMatchState: 3 engaged, 4 post-round, 5 complete).
local function Over(L)
    if L and L.complete then return true end
    local st = Num(Safe(C_PvP and C_PvP.GetActiveMatchState))
    return st ~= nil and st >= 4
end

-- The winner, only once the match is over. Mid-match this client answers
-- 0 (Horde) to GetActiveMatchWinner: Joe's 3.9.0 Arathi loss (2026-12-18,
-- 980 to 2,000) was read as a Horde win when a /reload mid-match ran
-- Leaving, and that stale winner was kept to the end.
local function Winner(L)
    if not Over(L) then return nil end
    local w = Num(Safe(C_PvP and C_PvP.GetActiveMatchWinner))
    if w == nil then w = Num(Safe(GetBattlefieldWinner)) end
    if w == 0 then return "Horde" elseif w == 1 then return "Alliance" end
end

local function RunTime() return Num(Safe(GetBattlefieldInstanceRunTime)) end

---------------------------------------------------------------------------
-- The store
---------------------------------------------------------------------------

local function MyKey() return ns.myFull or ns.myName end
Battle.MyKey = MyKey

local function Store()
    if not (db and gdb) then return nil end
    local key = MyKey()
    if not key then return nil end
    gdb.bgChars = type(gdb.bgChars) == "table" and gdb.bgChars or {}
    local b = gdb.bgChars[key]
    if type(b) ~= "table" then b = { v = Battle.VERSION } gdb.bgChars[key] = b end
    local ok, _, class = pcall(UnitClass, "player")
    b.class, b.faction = (ok and type(class) == "string") and class or b.class, faction or b.faction
    b.matches, b.totals, b.laurels, b.rep = b.matches or {}, b.totals or {}, b.laurels or {}, b.rep or {}
    return b
end
Battle.Store = Store

local function Total(bg)
    local b = Store()
    local t = b.totals[bg]
    if not t then
        t = { n = 0, w = 0, l = 0, left = 0, kb = 0, d = 0, hk = 0, dmg = 0, heal = 0, secs = 0, rep = 0,
            cols = {}, place = {}, unplaced = 0, streak = 0, best = 0 }
        b.totals[bg] = t
    end
    return t
end
Battle.Total = Total

---------------------------------------------------------------------------
-- The match in progress (the store's live)
---------------------------------------------------------------------------

local live   -- the store's live while a match is open
local ticker

-- One moment of the replay's timeline (3.10). Each entry is a list:
-- { seconds since you came in, kind, ... }. Kinds:
--   g            the gates open
--   a/d base side me who   an assault (or a claim) / a defence; me = 1 when it
--                was you, else false; who: the name the message gives (3.10.5)
--   t base side  a base taken
--   s mine theirs      the score, when it changed (at most once a tick)
--   z base       where you are: a base's key, or "-" between the bases
--   x base x y   you died (base or "-"; x, y on the battleground's map, when read)
--   v            you're back in the fight
--   k honour     honour came in (3.10.5): 1 to 7 is an honorable kill, 80 the
--                match's bonus, 81 to 87 both in one line
--   h side       a side is near victory (the herald)
--   r            a /reload, disconnect or crash: the time before it is a gap
--   e            the match is over
-- Only what the game lets an addon read mid-match: never anyone's position
-- (yours included), never a kill or death but yours. It stays on this PC:
-- nothing here is shared.
local function TL(...)
    if not live then return end
    live.tl = live.tl or {}
    if #live.tl >= Battle.TL_MAX then return end
    live.tl[#live.tl + 1] = { math.max(0, Now() - live.at), ... }
end
Battle.TL = TL

-- The fight is on: after the gates, before the end. The countdown in your
-- den and the scoreboard afterwards are no part of where you've been.
local function Fighting()
    if live.complete then return false end
    if live.gates or live.late then return true end
    local st = Num(Safe(C_PvP and C_PvP.GetActiveMatchState))
    return st == nil or st >= 3
end

-- The score for a match's own side: { mine, theirs, max }, or nil. Not once
-- you've left: the match stays open 5 s more, and what the widget says
-- outside is no part of it.
function Battle.ScoreOf(L)
    local sc = not L.left and Score()
    if sc then return { sc[L.side], sc[L.side == "Horde" and "Alliance" or "Horde"], sc.max } end
end

-- Who holds each base when you come in, from the game's own landmarks: a
-- late join or a /reload missed the messages that said so. Read once; the
-- messages carry it from there. When a base being taken turns isn't
-- readable, so it gets no countdown.
local function SeedBases()
    local L = live
    local poi, f = Battle.POI[L.bg], BY[L.bg]
    if not (L.seed and poi and f and f.map and C_AreaPoiInfo and C_AreaPoiInfo.GetAreaPOIForMap) then return end
    local ids = Safe(C_AreaPoiInfo.GetAreaPOIForMap, f.map)
    if type(ids) ~= "table" then return end
    for _, id in ipairs(ids) do
        local info = Safe(C_AreaPoiInfo.GetAreaPOIInfo, f.map, id)
        local p = type(info) == "table" and Str(info.name) and PlaceBy(L.bg, "name", info.name)
        local i = p and poi[p.key] and Num(info.textureIndex)
        i = i and i - poi[p.key]
        if i and i >= 0 and i <= 4 then
            L.seed = nil
            local b = L.base[p.key] or {}
            L.base[p.key] = b
            local cont = i == 1 and "Alliance" or i == 3 and "Horde" or nil
            if cont ~= b.cont then b.cont, b.contAt = cont, nil end
            if i == 2 or i == 4 then b.owner = i == 2 and "Alliance" or "Horde" elseif i == 0 then b.owner = nil end
        end
    end
end

local function PlaceState(bg)
    local s = {}
    for _, p in ipairs(Places(bg) or {}) do s[p.key] = { t = 0, h = 0, s = 0, f = 0, secs = 0, held = 0 } end
    return s
end

local function Tick()
    if not live then return end
    live.seen = Now()
    local rt = RunTime()
    if rt then live.runtime = rt end
    local sub = Str(Safe(GetSubZoneText))
    local p = sub and PlaceBy(live.bg, "name", sub)
    if live.seed then SeedBases() end
    if not Fighting() then
        -- waiting for the gates, or it's over: no time counted
    elseif p and live.place then live.place[p.key].secs = live.place[p.key].secs + 5
    elseif live.place then
        -- between the bases: the roads (shared with the HUD's "Where you've been")
        live.road = live.road or { secs = 0, f = 0 }
        live.road.secs = live.road.secs + 5
    end
    -- your first move: where you are two minutes after the gates
    if live.gates and not live.first and Now() - live.gates >= 120 then live.first = p and p.key or "-" end
    local here = p and p.key or "-"
    if live.place and live.zone ~= here and not live.dead then live.zone = here TL("z", here) end
    local sc = Score()
    if sc then
        local mine, theirs = sc[live.side], sc[live.side == "Horde" and "Alliance" or "Horde"]
        live.score = { mine, theirs, sc.max }
        live.behind = math.max(live.behind or 0, theirs - mine)
        if live.place and (live.lastSc == nil or live.lastSc[1] ~= mine or live.lastSc[2] ~= theirs) then
            live.lastSc = { mine, theirs }
            TL("s", mine, theirs)
        end
    end
end

local function StartTicker()
    if ticker and ticker.Cancel then ticker:Cancel() end
    ticker = C_Timer.NewTicker(5, Tick)
end
local function StopTicker()
    if ticker and ticker.Cancel then ticker:Cancel() end
    ticker = nil
end

local function Begin(bg)
    local b = Store()
    local rep = Battle.Rep(bg)
    live = { bg = bg, at = Now(), seen = Now(), side = Side(), rep0 = rep and rep.cur, repId = rep and rep.id,
        place = PlaceState(bg), base = {}, runtime = RunTime(), seed = true }
    b.live = live
    SeedBases()
    -- the gates: already open when you came in means you joined late
    C_Timer.After(2, function()
        if live and live.bg == bg and not live.gates then
            local st = Num(Safe(C_PvP and C_PvP.GetActiveMatchState))
            if st and st >= 3 then live.late = true end
        end
    end)
end

-- A message from the battleground (CHAT_MSG_BG_SYSTEM_*): who did what where.
-- side: the side the event names ("Alliance", "Horde"; nil for neutral).
function Battle.Message(text, side)
    if not live or type(text) ~= "string" or Secret(text) then return end
    local low = text:lower()
    if not live.gates and low:find("has begun") then live.gates = Now() TL("g") end
    local places = Places(live.bg)
    if not places then return end
    if low:find("near victory", 1, true) then
        if side and not (live.herald and live.herald[side]) then
            live.herald = live.herald or {}
            live.herald[side] = true
            TL("h", side)
        end
        return
    end
    local place
    for _, p in ipairs(places) do if low:find(p.word, 1, true) then place = p break end end
    if not place then return end
    local now, mine = Now(), live.side
    local b = live.base[place.key] or {}
    live.base[place.key] = b
    local P = live.place[place.key]
    local who, verb = text:match("^(.-) (claims) the "), nil
    if who then verb = "assault" else
        who = text:match("^(.-) has assaulted the ")
        if who then verb = "assault" else
            who = text:match("^(.-) has defended the ")
            if who then verb = "defend" end
        end
    end
    local took = text:match("^The (%a+) has taken the ")
    if verb == "assault" then
        local me = IsMe(who)
        TL("a", place.key, side, me and 1 or false, who)
        b.cont, b.contAt = side, now
        if me then
            P.t = P.t + 1
            b.mine = now
            live.firstTake = live.firstTake or place.key
        elseif side ~= mine then
            b.mine = nil
        end
        live.firstClaim = live.firstClaim or side
    elseif verb == "defend" then
        TL("d", place.key, side, IsMe(who) and 1 or false, who)
        if IsMe(who) then
            P.s = P.s + 1
            if b.contAt then
                local spare = Battle.TURN - (now - b.contAt)
                if spare >= 0 and (live.spare == nil or spare < live.spare) then
                    live.spare, live.spareAt = spare, place.key
                end
            end
        end
        if side ~= mine then b.mine = nil end
        b.owner, b.cont, b.contAt = side, nil, nil
    elseif took then
        TL("t", place.key, took)
        if b.mine and took == mine then P.h = P.h + 1 end
        -- your side took it, whoever raised the banner (the Summary's map:
        -- your win rate in the matches your side held each base)
        if took == mine then P.held = (P.held or 0) + 1 end
        b.mine, b.owner, b.cont, b.contAt = nil, took, nil, nil
    end
end

-- An honour line (CHAT_MSG_COMBAT_HONOR_GAIN, readable inside): the only
-- word the game gives mid-match on when you earned a kill. The amount is
-- kept as said; the replay tells a kill from a bonus.
function Battle.Honor(text)
    if not live or not live.place or live.complete or type(text) ~= "string" or Secret(text) then return end
    local n = tonumber(text:match("awarded (%d+) [Hh]onou?r"))
    if n and n > 0 then TL("k", n) end
end

function Battle.Died()
    if not live then return end
    live.deaths = (live.deaths or 0) + 1
    local sub = Str(Safe(GetSubZoneText))
    local p = sub and PlaceBy(live.bg, "name", sub)
    if live.place then
        -- where you fell: the release spot on the battleground's map (probe2)
        local f, x, y = BY[live.bg], nil, nil
        local pos = f and f.map and C_DeathInfo and C_DeathInfo.GetDeathReleasePosition
            and Safe(C_DeathInfo.GetDeathReleasePosition, f.map)
        if type(pos) == "table" and not Secret(pos) then
            if pos.GetXY then
                local ok, a, c = pcall(pos.GetXY, pos)
                if ok then x, y = a, c end
            end
            x, y = Num(x or pos.x), Num(y or pos.y)
        end
        if x and y and x > 0 and y > 0 and x < 1 and y < 1 then
            x, y = math.floor(x * 1000 + 0.5) / 1000, math.floor(y * 1000 + 0.5) / 1000
        else
            x, y = nil, nil
        end
        live.dead = true
        TL("x", p and p.key or "-", x, y)
    end
    if p and live.place then live.place[p.key].f = live.place[p.key].f + 1
    elseif live.place then
        live.road = live.road or { secs = 0, f = 0 }
        live.road.f = live.road.f + 1
    end
end

-- Back in the fight after a death (released and risen, or resurrected).
function Battle.Alive()
    if not live or not live.dead then return end
    if UnitIsDeadOrGhost and Safe(UnitIsDeadOrGhost, "player") == true then return end
    live.dead = nil
    live.zone = nil   -- the next tick says where you came back
    TL("v")
end

-- The end: the winner, the length and every row. Read twice (1 s and 4 s
-- after the end), the second filling what the first missed.
local function ReadEnd()
    if not live then return end
    live.winner = live.winner or Winner(live)
    live.len = live.len or Num(Safe(C_PvP and C_PvP.GetActiveMatchDuration))
    if live.len == 0 then live.len = nil end
    local rows = MergeRows(live.rows, Rows())
    if #rows > 0 then live.rows = rows end
    local cols = Columns()
    if next(cols) then live.colNames = cols end
    local sc = Score()
    if sc then live.score = { sc[live.side], sc[live.side == "Horde" and "Alliance" or "Horde"], sc.max } end
    live.ended = true
end

function Battle.Complete()
    if not live then return end
    live.complete = Now()
    TL("e")
    C_Timer.After(1, ReadEnd)
    C_Timer.After(4, ReadEnd)
end

-- The loading screen starts: your own row once more, before it's gone.
function Battle.Leaving()
    if not live then return end
    live.left = Now()
    if not live.ended then
        local rows = MergeRows(live.rows, Rows())
        if #rows > 0 then live.rows = rows end
    end
    -- (a /reload also leaves the world: Winner() is nil until the end)
    if not live.winner then live.winner = Winner(live) end
end

---------------------------------------------------------------------------
-- Finishing a match: the record, the totals, the laurels, the foes
---------------------------------------------------------------------------

local function Grudged(name)
    return ns.Grudge and ns.Grudge.Get and ns.Grudge.Get(name) and true or false
end

-- live -> the match record kept in the store's matches
local function Record(L)
    local m = { bg = L.bg, at = L.at, side = L.side, late = L.late, partial = L.partial,
        len = L.len or ((L.complete or L.left or L.seen or L.at) - (L.gates or L.at)),
        -- when it ended or you left (the replay's span is at .. over)
        over = L.complete or L.left or L.seen }
    local winner = L.winner
    -- the final score settles it when one side reached the top (Arathi's
    -- 2,000): a winner that disagrees with it was misread
    local sc = L.score
    if sc and sc[1] and sc[2] and sc[3] and sc[3] > 0 and (sc[1] >= sc[3]) ~= (sc[2] >= sc[3]) then
        local other = L.side == "Horde" and "Alliance" or "Horde"
        winner = sc[1] >= sc[3] and L.side or other
    end
    if winner then m.res = winner == L.side and "won" or "lost" elseif not L.ended then m.res = "left" end
    local own
    for _, r in ipairs(L.rows or {}) do if r.me then own = r end end
    if own then
        m.kb, m.d, m.hk, m.dmg, m.heal = own.kb, own.d or L.deaths, own.hk, own.dmg, own.heal
        m.cols = next(own.cols) and own.cols or nil
        if (own.honor or 0) > 0 then m.honor = own.honor end
    else
        m.d = L.deaths
    end
    -- your side's best figures, and who stood with you or against you
    local best = { kb = 0, heal = 0, dmg = 0 }
    -- every teammate by name: which circle they're in (guild, friends) is
    -- decided when they're shown, not here (BattleStats.Mates)
    local team, grudges, foes, mates, teamC = {}, {}, {}, {}, {}
    for _, r in ipairs(L.rows or {}) do
        if r.side == L.side then
            for k in pairs(best) do if (r[k] or 0) > best[k] then best[k] = r[k] end end
            if not r.me then
                team[#team + 1] = r.name
                if r.class then teamC[r.name] = r.class end
                -- a grudge can stand on your own side too (Joe, test11)
                if Grudged(r.name) then mates[#mates + 1] = r.name end
            end
        elseif r.side then
            foes[#foes + 1] = r
            if Grudged(r.name) then grudges[#grudges + 1] = r.name end
        end
    end
    if own then
        m.top = {}
        for k, v in pairs(best) do if (own[k] or 0) > 0 and own[k] >= v then m.top[k] = true end end
        if not next(m.top) then m.top = nil end
    end
    if #team > 0 then m.team = team end
    -- their classes, for class-coloured names (Joe, test11: who you fought beside)
    if next(teamC) then m.teamC = teamC end
    if #grudges > 0 then m.grudges = grudges end
    if #mates > 0 then m.grudgeMates = mates end
    if L.road and (L.road.secs > 0 or L.road.f > 0) then m.road = { secs = L.road.secs, f = L.road.f } end
    m.foes = foes
    if L.score then m.score = { L.score[1], L.score[2] } end
    if (L.behind or 0) > 0 then m.behind = L.behind end
    -- the replay's timeline (3.10): only a match whose bases were followed
    if L.tl and #L.tl > 0 and Places(L.bg) then m.tl = L.tl end
    m.firstClaim = L.firstClaim and (L.firstClaim == L.side and "us" or "them") or nil
    -- per place: kept only when it agrees with the scoreboard's columns
    if L.place and Places(L.bg) then
        local t, s, any = 0, 0, false
        for _, P in pairs(L.place) do
            t, s = t + P.t, s + P.s
            if P.t + P.s + P.f + P.secs + (P.held or 0) > 0 then any = true end
        end
        local ca = m.cols and m.cols[Battle.ASSAULTED]
        local cd = m.cols and m.cols[Battle.DEFENDED]
        if (ca and t > ca) or (cd and s > cd) then
            m.placeDropped = true
        elseif any then
            m.place = {}
            for k, P in pairs(L.place) do
                if P.t + P.s + P.f + P.secs + (P.held or 0) > 0 then
                    m.place[k] = { t = P.t, h = P.h, s = P.s, f = P.f, secs = P.secs, held = (P.held or 0) > 0 and P.held or nil }
                end
            end
            m.unplaced = ((ca or t) - t) + ((cd or s) - s)
            if m.unplaced == 0 then m.unplaced = nil end
        end
        m.first = L.first ~= "-" and L.first or nil
        m.spare, m.spareAt = L.spare, L.spareAt
    end
    return m
end

local function AddFoes(m)
    if not gdb then return end
    gdb.bgFoes = type(gdb.bgFoes) == "table" and gdb.bgFoes or {}
    local F = gdb.bgFoes
    for _, r in ipairs(m.foes or {}) do
        local k = Key(r.name)
        if k ~= "" then
            local e = F[k]
            if not e then e = { n = r.name, met = 0, won = 0, first = m.at } F[k] = e end
            e.c = r.class or e.c
            -- their side (Joe, test11: Horde and Alliance apart): the row's
            -- faction when the scoreboard gives it, else the other side's
            local mine = UnitFactionGroup and UnitFactionGroup("player")
            e.side = (r.faction == 0 and "Horde") or (r.faction == 1 and "Alliance")
                or e.side or (mine == "Horde" and "Alliance" or mine == "Alliance" and "Horde" or nil)
            e.met, e.last = e.met + 1, m.at
            if m.res == "won" then e.won = e.won + 1 end
        end
    end
    -- the cap: the oldest met once go first, then the oldest
    local n, list = 0, {}
    for k, e in pairs(F) do n = n + 1 list[#list + 1] = { k = k, e = e } end
    if n > Battle.FOES then
        table.sort(list, function(a, b)
            local ao, bo = a.e.met <= 1, b.e.met <= 1
            if ao ~= bo then return ao end
            return (a.e.last or 0) < (b.e.last or 0)
        end)
        for i = 1, n - Battle.FOES do F[list[i].k] = nil end
    end
end

local function AddTotals(m)
    local t = Total(m.bg)
    t.n = t.n + 1
    if m.res == "won" then t.w, t.streak = t.w + 1, t.streak + 1 t.best = math.max(t.best, t.streak)
    elseif m.res == "lost" then t.l, t.streak = t.l + 1, 0
    elseif m.res == "left" then t.left = t.left + 1 end
    for _, k in ipairs({ "kb", "d", "hk", "dmg", "heal" }) do t[k] = t[k] + (m[k] or 0) end
    t.secs = t.secs + (m.len or 0)
    t.rep = t.rep + (m.rep or 0)
    if m.honor then t.honor = (t.honor or 0) + m.honor end
    if m.road then
        t.road = t.road or { secs = 0, f = 0 }
        t.road.secs, t.road.f = t.road.secs + m.road.secs, t.road.f + m.road.f
    end
    for id, v in pairs(m.cols or {}) do t.cols[id] = (t.cols[id] or 0) + v end
    for k, P in pairs(m.place or {}) do
        local T = t.place[k] or { t = 0, h = 0, s = 0, f = 0, secs = 0 }
        t.place[k] = T
        for f, v in pairs(P) do T[f] = (T[f] or 0) + v end
    end
    t.unplaced = t.unplaced + (m.unplaced or 0)
    t.first, t.last = t.first or m.at, m.at
end

local function Keep(m)
    local b = Store()
    b.matches[#b.matches + 1] = m
    local n = 0
    for i = #b.matches, 1, -1 do
        if b.matches[i].bg == m.bg then
            n = n + 1
            if ns.Campaign and ns.Campaign.FavoriteAt(b.matches[i].at) then   -- a favorite campaign keeps its matches
            elseif n > Battle.KEEP then table.remove(b.matches, i)
            elseif n > Battle.TL_KEEP then b.matches[i].tl = nil end
        end
    end
end

local function Finish()
    local b = Store()
    local L = b and b.live
    if not L then return end
    b.live, live = nil, nil
    StopTicker()
    local ok, m = pcall(Record, L)
    if not ok then ns.Print("couldn't record that battleground: " .. tostring(m)) return end
    -- reputation: what this match gave, read a few seconds after leaving
    local rep = L.repId and RepRead(L.repId)
    if rep then
        b.rep[L.repId] = rep
        if L.rep0 and m.res ~= "left" then m.rep = rep.cur - L.rep0 end
    end
    local foes = m.foes
    m.foes, m.foesN = nil, foes and #foes or nil
    AddTotals(m)
    Keep(m)
    if ns.Laurels then
        local ok2, err = pcall(ns.Laurels.Award, m)
        if not ok2 then ns.Print("couldn't weigh that match's laurels: " .. tostring(err)) end
    end
    AddFoes({ foes = foes, at = m.at, res = m.res })
    -- its summary to the guild and your allies, when sharing is on (BattleShare.lua)
    if ns.BattleShare then
        local ok3, err = pcall(ns.BattleShare.Queue, m, foes)
        if not ok3 then ns.Print("couldn't share that match: " .. tostring(err)) end
    end
    if ns.Chronicle and ns.Chronicle.Refresh then ns.Chronicle.Refresh() end
    return m
end
Battle.Finish = Finish

-- 3.9.1, once per account: matches 3.9.0 kept as won although the other
-- side reached the top score (a /reload mid-match read the winner too
-- early). Each becomes lost; the totals, streaks and laurels follow. Only
-- Arathi, whose top is known (2,000); a match ended on time is left alone.
-- Not mended: enemies' "won against" counts (bgFoes) and matches already
-- shared with the guild.
local TOP = { AB = 2000 }
function Battle.Mend391()
    if not gdb or gdb.bgMend391 then return end
    gdb.bgMend391 = true
    local L = ns.Laurels
    for _, b in pairs(type(gdb.bgChars) == "table" and gdb.bgChars or {}) do
        local touched = {}
        for _, m in ipairs(type(b) == "table" and type(b.matches) == "table" and b.matches or {}) do
            local top, sc = TOP[m.bg], m.score
            if m.res == "won" and top and type(sc) == "table" and type(sc[1]) == "number" and type(sc[2]) == "number"
                and sc[2] >= top and sc[1] < top then
                m.res, m.mended = "lost", "3.9.1"
                touched[m.bg] = true
                local t = b.totals and b.totals[m.bg]
                if t then t.w, t.l = math.max(0, (t.w or 0) - 1), (t.l or 0) + 1 end
                -- its laurels, weighed again: drop the ones a loss doesn't earn, add the ones it does
                if L and L.For then
                    local had = {}
                    for _, k in ipairs(m.laurels or {}) do had[k] = true end
                    local got = {}
                    for _, l in ipairs(L.For(m.bg)) do
                        if l.f then
                            local slot = m.bg .. ":" .. l.key
                            local now = l.f(m) and not (l.place and m.place == nil) and true or false
                            local e = b.laurels and b.laurels[slot]
                            if had[l.key] and not now and e then
                                e.n = (e.n or 1) - 1
                                if e.n <= 0 then b.laurels[slot] = nil end
                            elseif now and not had[l.key] and b.laurels then
                                e = e or { first = m.at, n = 0 }
                                e.n, e.last = e.n + 1, math.max(e.last or 0, m.at or 0)
                                b.laurels[slot] = e
                            end
                            if now then got[#got + 1] = l.key end
                        elseif had[l.key] then
                            got[#got + 1] = l.key
                        end
                    end
                    m.laurels = #got > 0 and got or nil
                end
            end
        end
        for bg in pairs(touched) do
            local t = b.totals and b.totals[bg]
            if t then
                -- the streaks again, from the matches kept (oldest first)
                local run, best, kept = 0, 0, 0
                for _, m in ipairs(b.matches) do
                    if m.bg == bg then
                        kept = kept + 1
                        if m.res == "won" then run = run + 1 best = math.max(best, run)
                        elseif m.res == "lost" then run = 0 end
                    end
                end
                t.streak = run
                -- the best only when every match is still kept (trimming forgets older runs)
                if kept >= (t.n or 0) then t.best = best end
                -- standing laurels that no longer stand (First victory, Unbroken)
                for _, l in ipairs(L and L.For and L.For(bg) or {}) do
                    local slot = bg .. ":" .. l.key
                    local e = b.laurels and b.laurels[slot]
                    if l.s and e then
                        local step = L.Step(l, t)
                        if step == 0 then b.laurels[slot] = nil
                        elseif (e.step or 0) > step then e.step = step end
                    end
                end
            end
        end
    end
end

---------------------------------------------------------------------------
-- Entering and leaving
---------------------------------------------------------------------------

local leaving   -- a timer that finishes the match once you're out

function Battle.Entered()
    local b = Store()
    if not b then return end
    local okM, errM = pcall(Battle.Mend391)
    if not okM then ns.Print("couldn't check old battleground results: " .. tostring(errM)) end
    live = b.live
    local bg = Here()
    if not bg then
        StopTicker()
        if live then
            -- out: reputation settles a moment after the loading screen
            if leaving then leaving.dead = true end
            local token = {}
            leaving = token
            C_Timer.After(5, function()
                if token.dead or leaving ~= token then return end
                leaving = nil
                local ok, err = pcall(Finish)
                if not ok then ns.Print("couldn't close that match: " .. tostring(err)) end
                -- the exit hello Events.lua held back for this match (once a leaving)
                if ns.Exchange then pcall(ns.Exchange.OnLeaveInstance) end
            end)
        end
        return
    end
    if leaving then leaving.dead = true leaving = nil end
    if live then
        local rt = RunTime()
        local same = live.bg == bg and not live.ended and Now() - (live.seen or live.at) < 1800
            and not (rt and live.runtime and rt + 5000 < live.runtime)
        if same then
            -- a /reload, a disconnect or a crash: carry on, marked. Leaving
            -- ran on the way out, so its time and any winner it read before
            -- the end (3.9.0 kept a mid-match one) are dropped.
            live.partial = true
            live.seen = Now()
            live.left = nil
            if not live.complete then live.winner = nil end
            -- the gates opened during the loading screen: when, from the run time
            local st = Num(Safe(C_PvP and C_PvP.GetActiveMatchState))
            if rt and st == 3 and not live.gates and not live.late then
                live.gates = math.min(Now(), math.max(live.at, math.floor(Now() - rt / 1000 + Battle.GATES + 0.5)))
            end
            live.seed = true
            SeedBases()
            TL("r")
            StartTicker()
            return
        end
        Finish()
    end
    Begin(bg)
    StartTicker()
end

function Battle.State() return live end

function Battle.Reset()
    if gdb and gdb.bgChars and MyKey() then gdb.bgChars[MyKey()] = nil end
    live = nil
    StopTicker()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local ev = CreateFrame("Frame")
for _, e in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_LEAVING_WORLD", "PVP_MATCH_STATE_CHANGED", "PVP_MATCH_COMPLETE",
    "AREA_POIS_UPDATED",
    "CHAT_MSG_BG_SYSTEM_ALLIANCE", "CHAT_MSG_BG_SYSTEM_HORDE", "CHAT_MSG_BG_SYSTEM_NEUTRAL", "PLAYER_DEAD",
    "PLAYER_ALIVE", "PLAYER_UNGHOST", "CHAT_MSG_COMBAT_HONOR_GAIN" }) do
    pcall(ev.RegisterEvent, ev, e)
end
ev:SetScript("OnEvent", function(_, event, a1)
    if not db then return end
    local ok, err = pcall(function()
        if event == "PLAYER_ENTERING_WORLD" then Battle.Entered()
        elseif event == "PLAYER_LEAVING_WORLD" then Battle.Leaving()
        elseif event == "PVP_MATCH_COMPLETE" then Battle.Complete()
        elseif event == "PVP_MATCH_STATE_CHANGED" then
            local st = Num(Safe(C_PvP and C_PvP.GetActiveMatchState))
            if live and st == 3 and not live.gates then live.gates = Now() end
        elseif event == "PLAYER_DEAD" then Battle.Died()
        elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then Battle.Alive()
        elseif event == "CHAT_MSG_COMBAT_HONOR_GAIN" then Battle.Honor(a1)
        elseif event == "AREA_POIS_UPDATED" then if live then Battle.LearnPlaces() SeedBases() end
        elseif event == "CHAT_MSG_BG_SYSTEM_ALLIANCE" then Battle.Message(a1, "Alliance")
        elseif event == "CHAT_MSG_BG_SYSTEM_HORDE" then Battle.Message(a1, "Horde")
        elseif event == "CHAT_MSG_BG_SYSTEM_NEUTRAL" then Battle.Message(a1, nil) end
    end)
    if not ok and not Battle.warned then
        Battle.warned = true
        ns.Print("battleground recording hit a snag (" .. tostring(err) .. "); the match keeps what it has.")
    end
end)
