-- Warpath: OldJournal (3.10.5)
-- Reads the Forever Dungeon Journal addon's run log, once a character, for the
-- dungeon runs from before Warpath kept them (Joe, 2026-12-22). Only its saved
-- table is read, never written, and only what has the shape we know: a run
-- with anything else in it is left out. Deeds.lua (TakeJournal) files them.
--   ForeverDungeonJournalCharacterDB.runLog.runs[n] = { map = instance ID,
--     instanceName, closed, firstKill, lastSeen, deaths, money, itemValue,
--     kills = { { t, b = boss, r = 1 (a rare), ev = 1 (the game confirmed it),
--       x = the experience it gave (none at the top level) } },
--     exits = { { t, back } }, party = { ["First-Last"] = CLASS },
--     needs = { { at, id = item, res = "won" / "lost", n = what you rolled (older
--       ones have none), roll = the client's number for the roll, not yours } } }
local ADDON, ns = ...
local OJ = {}
ns.OldJournal = OJ

local JOIN = 30 * 60      -- as Deeds: out and back in within this is the same run

local function T(v) return type(v) == "table" and v or {} end
local function N(v) return type(v) == "number" and v == v and v >= 0 and v or nil end
local function S(v) return type(v) == "string" and v ~= "" and #v <= 80 and v or nil end

-- One of its runs as Deeds writes one, or nil.
local function Run(x)
    if type(x) ~= "table" or x.closed ~= true then return nil end
    local id, name, go, stop = N(x.map), S(x.instanceName), N(x.firstKill), N(x.lastSeen)
    if not (id and id > 0 and name and go and stop and go > 1e9 and stop >= go and stop <= time() + 60) then return nil end
    local r = { id = id, name = name, kind = "party", journal = true, guess = true, t = go, go = go, fight = go, stop = stop,
        unsure = x.unsure, bosses = {}, kills = 0, deaths = N(x.deaths) or 0, gold = N(x.money) or 0, goods = N(x.itemValue) or 0, party = {}, outSecs = 0 }
    local DL, had = ns.DungeonLore, {}
    local known = DL.Adopt(id, name)
    for _, k in ipairs(T(x.kills)) do
        local t = type(k) == "table" and N(k.t)
        if t and t >= go and t <= stop then
            r.kills, r.fight = r.kills + 1, math.max(r.fight, t)
            if (N(k.x) or 0) > 0 then r.xp = true end
            local b = S(k.b)
            -- a rare counts only when the game ran it as a boss fight, as in Warpath's own runs
            if b and (not k.r or k.ev) then
                b = DL.CanonicalBoss(id, name, b)
                local listed = k.ev ~= nil or not known
                for _, list in ipairs(known and { known.bosses, known.extra } or {}) do
                    for _, e in ipairs(list) do if e == b then listed = true end end
                end
                if listed and not had[b] then
                    had[b] = true
                    r.bosses[#r.bosses + 1] = { name = b, t = t }
                end
            end
        end
    end
    if r.kills == 0 then return nil end
    table.sort(r.bosses, function(a, b) return a.t < b.t end)
    for _, b in ipairs(r.bosses) do
        local isEnd, on = DL.IsEnd(id, name, b.name)
        if isEnd then r.clear, r.wing, r.done = true, b.name, not on or nil end
    end
    for _, e in ipairs(T(x.exits)) do
        local out, back = type(e) == "table" and N(e.t), type(e) == "table" and N(e.back)
        if out and back and back > out and back <= stop then r.outSecs = r.outSecs + back - out end
    end
    -- (everyone who was in the group at some point, so it can be more than four)
    local me = (ns.myFull or ""):gsub("%s", "-")
    for who, class in pairs(T(x.party)) do
        if S(who) and who ~= me then
            r.party[#r.party + 1] = { name = who:match("^[^%-]+") or who, full = (who:gsub("%-", " ")), class = S(class) }
        end
    end
    table.sort(r.party, function(a, b) return a.name < b.name end)
    return r
end

-- It can log two copies of a dungeon as one run (Joe's two Upper Spires of
-- Nov 25, an hour apart, 2h 16m together). A boss the game confirmed falls
-- once a copy, so a second time is another copy. It's cut at the longest
-- pause between the two that you left the dungeon in, else at the longest.
-- Returns the kill the second copy begins with.
local function Second(kills, exits)
    local had = {}
    for i, k in ipairs(kills) do
        local b = type(k) == "table" and k.ev and S(k.b)
        if b and had[b] then
            local at, long, left = nil, -1, false
            for j = had[b] + 1, i do
                local t0, t1 = N(T(kills[j - 1]).t), N(T(kills[j]).t)
                if t0 and t1 then
                    local out = false
                    for _, e in ipairs(exits) do local t = N(T(e).t) if t and t >= t0 and t <= t1 then out = true end end
                    if out and not left or out == left and t1 - t0 > long then at, long, left = j, t1 - t0, out end
                end
            end
            return at
        elseif b then had[b] = i end
    end
end
-- Its deaths, coin and items are one figure for both: they go with the copy
-- that has more kills, and the other is unsure (no "Untouched" on a guess).
local Copies
function Copies(x)
    if type(x) ~= "table" or type(x.kills) ~= "table" then return { x } end
    local kills, exits = x.kills, T(x.exits)
    local at = Second(kills, exits)
    local go = at and N(kills[at].t)
    if not go then return { x } end
    local a, b = {}, {}
    for k, v in pairs(x) do a[k], b[k] = v, v end
    a.kills, b.kills, a.exits, b.exits = {}, {}, {}, {}
    for i, k in ipairs(kills) do local p = i < at and a or b p.kills[#p.kills + 1] = k end
    a.lastSeen, b.firstKill = N(kills[at - 1].t), go
    for _, e in ipairs(exits) do
        local t = N(T(e).t)
        if t and t < go then a.exits[#a.exits + 1] = e a.lastSeen = math.max(a.lastSeen or t, t) else b.exits[#b.exits + 1] = e end
    end
    local less = #a.kills < #b.kills and a or b
    less.deaths, less.money, less.itemValue, less.unsure = 0, 0, 0, true
    local out = { a }
    for _, y in ipairs(Copies(b)) do out[#out + 1] = y end
    return out
end

-- Its log splits a run when you cross into another wing: joined again unless
-- the first part was done, or a boss died twice (another copy).
local function Join(a, b)
    if not a or a.id ~= b.id or a.done or b.go - a.stop > JOIN then return false end
    for _, x in ipairs(a.bosses) do for _, y in ipairs(b.bosses) do if x.name == y.name then return false end end end
    a.outSecs = a.outSecs + math.max(0, b.go - a.stop) + b.outSecs
    a.stop, a.fight, a.xp = b.stop, b.fight, a.xp or b.xp
    for _, k in ipairs({ "kills", "deaths", "gold", "goods" }) do a[k] = a[k] + b[k] end
    for _, y in ipairs(b.bosses) do a.bosses[#a.bosses + 1] = y end
    if b.clear then a.clear, a.wing, a.done = true, b.wing, b.done end
    if #b.party > 0 then a.party = b.party end
    return true
end

local function Log()
    local db = ForeverDungeonJournalCharacterDB
    local runs = type(db) == "table" and type(db.runLog) == "table" and db.runLog.runs
    if type(runs) ~= "table" or #runs == 0 then return nil end
    return runs
end

-- Every Need roll in its finished runs, oldest first: { t, dg, id, won, roll }.
-- won is nil when it never saw how the roll ended (Life.lua keeps them).
function OJ.Needs()
    local out = {}
    for _, x in ipairs(Log() or {}) do
        local dg = type(x) == "table" and x.closed == true and N(x.map)
        for _, d in ipairs(dg and dg > 0 and T(x.needs) or {}) do
            local t, id = type(d) == "table" and N(d.at), type(d) == "table" and N(d.id)
            if t and t > 1e9 and t <= time() + 60 and id and id > 0 then
                local won
                if d.res == "won" then won = true elseif d.res == "lost" then won = false end
                local n = N(d.n)
                out[#out + 1] = { t = t, dg = dg, id = id, won = won, roll = n and n >= 1 and n <= 100 and n or nil }
            end
        end
    end
    table.sort(out, function(a, b) if a.t ~= b.t then return a.t < b.t end return a.id < b.id end)
    return out
end

-- Every finished run it holds for this character, oldest first; nil when
-- that addon isn't loaded or its log isn't one we know.
function OJ.Read()
    local runs = Log()
    if not runs then return nil end
    local list, out = {}, {}
    for _, x in ipairs(runs) do
        local cut, parts = pcall(Copies, x)
        for _, y in ipairs(cut and parts or { x }) do
            local ok, r = pcall(Run, y)
            if ok and r then list[#list + 1] = r end
        end
    end
    table.sort(list, function(a, b) return a.go < b.go end)
    for _, r in ipairs(list) do
        if not Join(out[#out], r) then out[#out + 1] = r end
    end
    return out
end
