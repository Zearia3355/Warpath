-- Warpath: Fights
-- What the Friends & Foes tab counts (3.10.6): your own fights from the pins
-- on the map, a circle's week from the war log, and what you and an ally did
-- together. It only reads; nothing here is saved.
--
-- A fight is every kill and death in one zone with less than an hour between
-- one and the next. A death's name is the game's own when it gave one
-- (sure, 3.12.0), else the recorder's best guess (Record.lua).
local ADDON, ns = ...

local db, gdb
ns.OnBind(function() db, gdb = ns.db, ns.gdb end)

local F = {}
ns.Fights = F
F.GAP = 3600
F.WEEK = 7 * 86400
F.SKIRMISH = 3         -- blows that make a line in a circle's latest fights
F.ROWS = 40

local function Norm(n) return (tostring(n or ""):gsub("[%s%-]", ""):lower()) end
F.Norm = Norm

-- ev: { t, k = "k" or "d", z, full, class, lv, ra, gu, ... } in any order ->
-- fights, newest first: { id, z, t, last, kills, deaths, ev (oldest first),
-- foes = { { full, class, lv, k, d } } }. A blow with no name has no foe.
function F.Group(ev)
    table.sort(ev, function(a, b) return a.t < b.t end)
    local out, open = {}, {}
    for _, e in ipairs(ev) do
        local f = open[e.z]
        if not f or e.t - f.last > F.GAP then
            f = { id = e.z .. ":" .. e.t, z = e.z, t = e.t, kills = 0, deaths = 0, foes = {}, has = {}, ev = {}, unseen = 0 }
            open[e.z] = f
            out[#out + 1] = f
        end
        f.last = e.t
        f.ev[#f.ev + 1] = e
        if e.k == "k" then f.kills = f.kills + 1 else f.deaths = f.deaths + 1 end
        if e.full then
            local key = Norm(e.full)
            local w = f.has[key]
            if not w then
                w = { full = e.full, k = 0, d = 0 }
                f.has[key] = w
                f.foes[#f.foes + 1] = w
            end
            w[e.k] = w[e.k] + 1
            w.class, w.lv, w.ra, w.gu = e.class or w.class, e.lv or w.lv, e.ra or w.ra, e.gu or w.gu
            if e.k == "d" then w.fell, w.paid = e.t, nil elseif w.fell and not w.paid then w.paid = e.t end
        else
            f.unseen = f.unseen + 1
        end
    end
    for _, f in ipairs(out) do
        -- whoever killed you most first, then whoever you killed most
        for i, w in ipairs(f.foes) do w.at = i end
        table.sort(f.foes, function(a, b)
            if a.d ~= b.d then return a.d > b.d end
            if a.k ~= b.k then return a.k > b.k end
            return a.at < b.at
        end)
    end
    table.sort(out, function(a, b) if a.t ~= b.t then return a.t > b.t end return a.z < b.z end)
    return out
end

-- This character's kills and deaths to players, as events.
local function Mine()
    local ev = {}
    for mapID, z in pairs(db and db.maps or {}) do
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "kill" then
                ev[#ev + 1] = { t = m[3], k = "k", z = mapID, full = m.f or m.n, class = m.c, lv = m.lv, ra = m.ra, gu = m.gu }
            elseif m[4] == "death" and (m.pvp or m.kf) then
                ev[#ev + 1] = { t = m[3], k = "d", z = mapID, full = m.kf or m.kn, class = m.kc, lv = m.lv, ra = m.ra, gu = m.gu, sure = m.ks }
            end
        end
    end
    return ev
end

-- Everyone else's kills this client knows of: Norm(victim) -> { { t, who } }.
local function OthersKills()
    local out = {}
    for _, p in ipairs(ns.LedgerCircle and ns.LedgerCircle.People("all") or {}) do
        if not p.mine then
            for _, e in ipairs(p.ev) do
                if e.kind == "K" and e.p and e.p.name then
                    local k = Norm(e.p.name)
                    out[k] = out[k] or {}
                    table.insert(out[k], { t = e.t, who = p.name })
                end
            end
        end
    end
    return out
end

-- The biggest fight of the last week: the most blows, the newest of equals.
local function Biggest(list)
    local best
    for _, f in ipairs(list) do
        if time() - f.last < F.WEEK and (not best or #f.ev > #best.ev) then best = f end
    end
    return best and #best.ev >= F.SKIRMISH and best or nil
end

local cache = {}

local function Kept(name, sig, make)
    local c = cache[name]
    if not c or c.sig ~= sig then
        c = { sig = sig, v = make() }
        cache[name] = c
    end
    return c.v
end

local function MarkSig()
    local n, last = 0, 0
    for _, z in pairs(db and db.maps or {}) do
        for _, m in ipairs(z.marks or {}) do
            if m[4] == "kill" or m[4] == "death" then n, last = n + 1, math.max(last, m[3]) end
        end
    end
    return n .. ":" .. last
end

-- Your fights, newest first, and the week's biggest (or nil). A foe who
-- killed you and whom a guildmate or an ally killed within the hour after
-- carries friend = { t, who }.
function F.List()
    local sig = MarkSig() .. "|" .. (ns.LedgerCircle and ns.LedgerCircle.Sig("all") or "")
    local list = Kept("mine", sig, function()
        local list, others = F.Group(Mine()), OthersKills()
        for _, f in ipairs(list) do
            for _, w in ipairs(f.foes) do
                for _, k in ipairs(w.fell and others[Norm(w.full)] or {}) do
                    if k.t > w.fell and k.t - w.fell <= F.GAP and (not w.friend or k.t < w.friend.t) then w.friend = k end
                end
            end
        end
        return list
    end)
    return list, Biggest(list)
end

---------------------------------------------------------------------------
-- A circle's week ("guild", "allies" or "all")
---------------------------------------------------------------------------

-- One person's kills and deaths as fights, each with who and class.
local function TheirFights(p)
    local ev = {}
    for _, e in ipairs(p.ev) do
        if e.map then
            ev[#ev + 1] = { t = e.t, k = e.kind == "K" and "k" or "d", z = e.map, full = e.p and e.p.name, class = e.p and e.p.class }
        end
    end
    local list = F.Group(ev)
    for _, f in ipairs(list) do f.who, f.class, f.mine = p.name, p.class, p.mine end
    return list
end

-- The fights worth a line, newest first: skirmishes, or every one of them
-- while there are few.
local function Rows(list)
    table.sort(list, function(a, b) return a.t > b.t end)
    local big = {}
    for _, f in ipairs(list) do if #f.ev >= F.SKIRMISH then big[#big + 1] = f end end
    if #big < 4 then big = list end
    local out = {}
    for i = 1, math.min(F.ROWS, #big) do out[i] = big[i] end
    return out
end

-- { kills, deaths, people = { { name, class, level, mine, kills, deaths, last, rows } },
--   rows, best } by the Ledger's rule: a kill two of them had credit for
-- counts on both rows and once in the total. people: by kills this week.
function F.Week(view)
    local LC = ns.LedgerCircle
    local sig = (LC and LC.Sig(view) or "") .. "|" .. math.floor(time() / 600)
    return Kept(view, sig, function()
        local w = { kills = 0, deaths = 0, people = {}, rows = {} }
        local from, recent = time() - F.WEEK, {}
        for _, p in ipairs(LC and LC.People(view) or {}) do
            local m = { name = p.name, class = p.class, level = p.level, mine = p.mine, kills = 0, deaths = 0 }
            for _, e in ipairs(p.ev) do
                m.last = math.max(m.last or 0, e.t)
                if e.t >= from then
                    if e.kind == "K" then
                        m.kills = m.kills + 1
                        if not e.shared then w.kills = w.kills + 1 end
                    else
                        m.deaths, w.deaths = m.deaths + 1, w.deaths + 1
                    end
                end
            end
            local fights, week = TheirFights(p), {}
            for _, f in ipairs(fights) do if f.last >= from then week[#week + 1] = f recent[#recent + 1] = f end end
            m.week = #week > 0
            m.rows = Rows(#week > 0 and week or fights)
            w.people[#w.people + 1] = m
        end
        for _, f in ipairs(recent) do
            local b = w.best
            if f.kills >= 2 and (not b or f.kills > b.kills or (f.kills == b.kills and f.deaths < b.deaths)) then w.best = f end
        end
        w.rows = Rows(recent)
        table.sort(w.people, function(a, b)
            if a.kills ~= b.kills then return a.kills > b.kills end
            if a.deaths ~= b.deaths then return a.deaths > b.deaths end
            if a.last ~= b.last then return (a.last or 0) > (b.last or 0) end
            return a.name < b.name
        end)
        return w
    end)
end

-- One person of a circle, by any spelling of their name, or nil.
function F.Person(view, name)
    local k = Norm(name)
    for _, p in ipairs(F.Week(view).people) do if Norm(p.name) == k then return p end end
end

---------------------------------------------------------------------------
-- You and an ally
---------------------------------------------------------------------------

-- chars: { [any] = { n = "First Last" } }, all of one player's characters.
-- { runs, side, mugs (received), ev = { { t, k, who, class, ... } } } newest
-- first. k "dg": a dungeon (name, clear), any of your characters'; "side": a
-- kill you both had credit for (foe, z) and "mg"/"mr": a mug to and from
-- them (kind, detail), this character's.
function F.Together(chars)
    local by = {}
    for _, c in pairs(chars or {}) do if c.n then by[Norm(c.n)] = c end end
    local out = { runs = 0, side = 0, mugs = 0, ev = {} }
    local function Add(c, e)
        e.who, e.class = c.n, c.k
        out.ev[#out.ev + 1] = e
    end
    for _, r in pairs(gdb and type(gdb.dgChars) == "table" and gdb.dgChars or {}) do
        for id, d in pairs(type(r.dg) == "table" and r.dg or {}) do
            for _, run in ipairs(type(d) == "table" and type(d.log) == "table" and d.log or {}) do
                for _, q in ipairs(type(run.party) == "table" and run.party or {}) do
                    local c = by[Norm(q.full or q.name)]
                    if c then
                        out.runs = out.runs + 1
                        Add(c, { t = run.t or 0, k = "dg", name = d.name or id, clear = run.clear })
                        break
                    end
                end
            end
        end
    end
    for mapID, z in pairs(db and db.maps or {}) do
        for _, m in ipairs(z.marks or {}) do
            for _, n in ipairs(m[4] == "kill" and type(m.with) == "table" and m.with or {}) do
                local c = by[Norm(n)]
                if c then
                    out.side = out.side + 1
                    Add(c, { t = m[3], k = "side", z = mapID, foe = m.f or m.n })
                    break
                end
            end
        end
    end
    local M = ns.Mugs
    for i = 1, #(M and M.ReadLog and db and db.mugs and db.mugs.log or {}) do
        local e = M.ReadLog(i)
        local c = e and by[Norm(e.who)]
        if c then
            if e.dir == "r" then out.mugs = out.mugs + 1 end
            Add(c, { t = e.t, k = e.dir == "r" and "mr" or "mg", kind = e.kind, detail = e.detail })
        end
    end
    table.sort(out.ev, function(a, b) return a.t > b.t end)
    return out
end
