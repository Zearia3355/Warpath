-- Warpath: the Atlas (3.9.0). Your travel, read for two places: the world
-- map's Atlas mode (Map.lua, off by default) and the Ledger's My Travels
-- spread (ChronLedgerTravels.lua). Nothing new is recorded here: roads come
-- from db.maps (Record.lua), dungeon runs and per-zone deeds from Deeds.lua.
-- Joe's brief (2026-12-16): your actual travel etched into the map, a view
-- you open; which lands you travel through and which dungeons you run, not
-- standing in a city. Look: docs/visual-language.md, section 10a.
local ADDON, ns = ...

local Atlas = {}
ns.Atlas = Atlas

local db, gdb
ns.OnBind(function() db, gdb = ns.db, ns.gdb end)

-- Cities: standing about in one is not travel.
Atlas.CITY = { [1453] = true, [1454] = true, [1455] = true, [1456] = true, [1457] = true, [1458] = true }

-- Roads: a stretch must be this worn to be drawn; under LESSER it's dotted.
Atlas.MIN, Atlas.LESSER = 0.6, 2.2

-- Each dungeon's door: instance ID (GetInstanceInfo's 8th value) -> the zone
-- its entrance is in and where on that zone's map. Raids too: a run is a run.
Atlas.DOORS = {
    [389] = { 1454, 0.52, 0.53 },   -- Ragefire Chasm
    [43]  = { 1413, 0.46, 0.36 },   -- Wailing Caverns
    [47]  = { 1413, 0.42, 0.90 },   -- Razorfen Kraul
    [129] = { 1413, 0.49, 0.95 },   -- Razorfen Downs
    [48]  = { 1440, 0.14, 0.14 },   -- Blackfathom Deeps
    [349] = { 1443, 0.29, 0.62 },   -- Maraudon
    [209] = { 1446, 0.39, 0.20 },   -- Zul'Farrak
    [429] = { 1444, 0.59, 0.44 },   -- Dire Maul
    [249] = { 1445, 0.52, 0.76 },   -- Onyxia's Lair
    [509] = { 1451, 0.30, 0.96 },   -- Ruins of Ahn'Qiraj
    [531] = { 1451, 0.27, 0.92 },   -- Temple of Ahn'Qiraj
    [36]  = { 1436, 0.42, 0.72 },   -- The Deadmines
    [34]  = { 1453, 0.41, 0.58 },   -- The Stockade
    [33]  = { 1421, 0.45, 0.68 },   -- Shadowfang Keep
    [90]  = { 1426, 0.24, 0.40 },   -- Gnomeregan
    [189] = { 1420, 0.83, 0.33 },   -- Scarlet Monastery
    [70]  = { 1418, 0.44, 0.12 },   -- Uldaman
    [109] = { 1435, 0.69, 0.53 },   -- The Temple of Atal'Hakkar
    [230] = { 1428, 0.29, 0.38 },   -- Blackrock Depths
    [229] = { 1428, 0.30, 0.35 },   -- Blackrock Spire
    [409] = { 1428, 0.28, 0.40 },   -- Molten Core
    [469] = { 1428, 0.31, 0.33 },   -- Blackwing Lair
    [289] = { 1422, 0.69, 0.73 },   -- Scholomance
    [329] = { 1423, 0.27, 0.12 },   -- Stratholme
    [533] = { 1423, 0.39, 0.26 },   -- Naxxramas
    [309] = { 1434, 0.53, 0.17 },   -- Zul'Gurub
}

-- This character's dungeons with a door we know and at least one run:
-- { id, name, runs, zone, x, y, best, last, kills, deaths, bosses }, most run first.
function Atlas.Doors()
    local key = ns.myFull or ns.myName
    local R = gdb and key and type(gdb.dgChars) == "table" and gdb.dgChars[key]
    local out = {}
    for id, d in pairs(R and R.dg or {}) do
        local at = Atlas.DOORS[id]
        if at and (d.runs or 0) > 0 then
            local bosses = 0
            for _, n in pairs(d.bosses or {}) do bosses = bosses + n end
            out[#out + 1] = { id = id, name = d.name or "?", runs = d.runs, zone = at[1], x = at[2], y = at[3],
                best = d.best, last = d.last, kills = d.kills or 0, deaths = d.deaths or 0, bosses = bosses }
        end
    end
    table.sort(out, function(a, b) if a.runs ~= b.runs then return a.runs > b.runs end return a.name < b.name end)
    return out
end

-- A zone's counters from Deeds (nil before any).
function Atlas.Stat(id) return db and db.zstat and db.zstat[id] end

-- Days you were in a land: the calendar days of its lingering visits and of
-- its deeds.
function Atlas.Days(id)
    local seen, n = {}, 0
    local function Add(t)
        if type(t) ~= "number" or t <= 0 then return end
        local k = date("%Y%m%d", t)
        if not seen[k] then seen[k], n = true, n + 1 end
    end
    local z = db and db.maps and db.maps[id]
    for _, a in ipairs(z and z.areas or {}) do
        for _, v in ipairs(a.v or {}) do Add(v.s) end
    end
    for _, d in ipairs(db and db.deeds or {}) do if d.z == id then Add(d.t) end end
    return n
end

-- The gear you found in a land and kept on: newest first.
function Atlas.Gear(id)
    local out = {}
    local list = db and db.deeds or {}
    for i = #list, 1, -1 do
        local d = list[i]
        if d.k == "gear" and d.z == id then out[#out + 1] = d end
    end
    return out
end

-- An item link's name ("[Kraul Gloves]" -> "Kraul Gloves").
function Atlas.ItemName(link)
    return type(link) == "string" and link:match("%[(.-)%]") or nil
end

-- "41g 17s"; under a gold "17s 4c"
function Atlas.Coin(c)
    c = math.floor(c or 0)
    local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
    if g > 0 then return s > 0 and ("%dg %ds"):format(g, s) or ("%dg"):format(g) end
    if s > 0 then return k > 0 and ("%ds %dc"):format(s, k) or ("%ds"):format(s) end
    return ("%dc"):format(k)
end

-- "Sunday, December 13, 9:40 pm"
function Atlas.When(t)
    local d = date("*t", t or 0)
    local h = d.hour % 12
    return (date("%A, %B %d", t or 0):gsub(" 0(%d)$", " %1")) .. ", " .. (h == 0 and 12 or h)
        .. (":%02d "):format(d.min) .. (d.hour < 12 and "am" or "pm")
end

-- Every worn stretch of a land's roads, towns left out: fn(ax, ay, bx, by, L)
-- in the land's own map fractions; L the stretch's strength.
function Atlas.Stretches(z, fn)
    if not (z and z.road) then return end
    local town = z.town or {}
    local function Pt(c)
        local x, y = z.cx and z.cx[c], z.cy and z.cy[c]
        if not x then x, y = (c % 96 + 0.5) / 96, (math.floor(c / 96) + 0.5) / 64 end
        return x, y
    end
    for k, e in pairs(z.road) do
        local a, b = math.floor(k / 10000), k % 10000
        local L = e.l or 0
        if L >= Atlas.MIN and not town[a] and not town[b] then
            local ax, ay = Pt(a)
            local bx, by = Pt(b)
            fn(ax, ay, bx, by, L)
        end
    end
end

-- A stretch's ink: width and alpha grow with use, never brightness.
function Atlas.Weight(L)
    local s = math.min(1, (L - Atlas.MIN) / 6)
    return 1.0 + 1.8 * s, 0.5 + 0.5 * math.min(1, (L - Atlas.MIN) / 3)
end

-- A land's miles (Record's yards).
function Atlas.Miles(id)
    local z = db and db.maps and db.maps[id]
    return math.floor((z and z.yards or 0) / 1760 + 0.5)
end
