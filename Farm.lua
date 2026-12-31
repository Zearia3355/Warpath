-- Warpath: Farm (3.11.1)
-- Farming: one dungeon over and over for its gold, a mode you turn on and off
-- (the overlays' right-click menus, or /warpath farm). Dungeons only.
--
-- A farm runs from Start to Stop: its runs and the time between them (the
-- reset, the selling, the repairs). Started inside, it counts from that run's
-- door; started outside, at once, and its dungeon is the first one entered.
-- Its gold is what Warpath counts as loot anyway (coin, and items at vendor
-- price), in its runs and in the open world; what a vendor pays isn't counted
-- again. It ends by itself IDLE after the last fight, loot or door, and then
-- its end is that moment; another dungeon ends it the same way and starts one
-- of its own.
--
-- Its runs are marked (run.farm = the farm's start, which is its name) and
-- stay out of the dungeon's own records: Fastest, Average, boss times, notes,
-- the chart (Deeds.lua, WriteRun). The totals have them.
--
-- Saved:
--   db.farm = { t, on (when Start was pressed), last (its last activity), id, name, gold }
--           the farm going on; also in the character's record (R.farm), so
--           the journal can show it on another character
--   db.doors = { { t, id, own, out, gone } ... } copies of a dungeon entered in
--           the last hour, farming or not (own: only you could reset it, as it
--           stood when you left at `out`; gone: it was reset since)
--   d.farm = { farms = { { t, stop, gold, runs, secs, n, clk, rich, richT, up } ... },
--              bfast = { [boss] = seconds }, door = { [run's t] = seconds } }
--           in a dungeon's record, oldest first; door: door to door times of the
--           runs saved before test30, whose own clock was another (Login)
--           runs and the time inside; n and clk: the ones with a fight and their
--           time, door to door (before test29 from first fight to last boss); rich: the most gold in one run; up: how many were in an
--           instance's second half (DungeonLore.HALVES). No stop: still going.
local ADDON, ns = ...
local Farm = {}
ns.Farm = Farm

local IDLE = 30 * 60             -- nothing going on for this long: it's over
local HOUR, LIMIT = 3600, 5      -- the game lets you into this many copies of a dungeon an hour
local OOPS = 60                  -- stopped this soon with no run done: it never was one
local FAIR = 30 * 60             -- shorter farms, or ones with no run done, aren't measured for the best gold an hour
local KEEP = 500                 -- farms a dungeon
Farm.LIMIT, Farm.IDLE = LIMIT, IDLE
Farm.DOORS = 3                   -- the clock a farm's run carries when it's from door to door and both were seen

local db

local function Rec() return ns.Deeds and ns.Deeds.Rec and ns.Deeds.Rec() end
local function Run() return ns.Deeds and ns.Deeds.Current and ns.Deeds.Current() end
local function Raid(r) return r and (r.kind == "raid" or ns.Deeds.IsRaid(r.id)) end
-- Are you in it (or a ghost on the way back)?
local function Inside(r) return r and (not r.out or r.deadOut) end

local function Set(f)
    db.farm = f
    local R = Rec()
    if R then R.farm = f end
end

local function Refresh()
    if ns.HudInstance and ns.HudInstance.Refresh then pcall(ns.HudInstance.Refresh) end
    if ns.UpdateHUD then pcall(ns.UpdateHUD) end
    if ns.HudRolls then pcall(ns.HudRolls.Relayout) end   -- (it keeps shut during a farm)
end

---------------------------------------------------------------- the record

-- A farm's row in its dungeon's record, made when it isn't there yet.
local function Row(d, t)
    d.farm = d.farm or { farms = {}, bfast = {}, door = {} }
    local list = d.farm.farms
    for i = #list, 1, -1 do if list[i].t == t then return list[i] end end
    local e = { t = t, gold = 0, runs = 0, secs = 0, n = 0, clk = 0, up = 0 }
    list[#list + 1] = e
    table.sort(list, function(a, b) return a.t < b.t end)
    return e
end

-- Gold an hour, and only of a farm long enough to say. In a view (Fold) the
-- farm going on counts too, as it stands: done is its runs that are over.
function Farm.Hourly(gold, secs) return (gold or 0) / math.max(60, secs or 0) * HOUR end
local function Fair(e) return e.stop and e.stop - e.t >= FAIR and (e.done or e.runs or 0) > 0 and Farm.Hourly(e.gold, e.stop - e.t) or nil end

-- A dungeon's farming records: { hour (best gold an hour) and hourT, rich
-- (most gold in a run) and richT, runs, secs }. A run's time: Farm.Best.
function Farm.Records(list)
    local r = { runs = 0, secs = 0 }
    for _, e in ipairs(list or {}) do
        local hour = Fair(e)
        if hour and (not r.hour or hour > r.hour) then r.hour, r.hourT = hour, e.t end
        if e.rich and (not r.rich or e.rich > r.rich) then r.rich, r.richT = e.rich, e.richT end
        r.runs, r.secs = r.runs + (e.runs or 0), r.secs + (e.secs or 0)
    end
    return r
end

-- A dungeon's farm runs, oldest first, from its one-line history (d.hist, the
-- last thousand runs): { t, secs, n (bosses), kills, gold, farm }. secs is door
-- to door, and nil when that isn't known for sure: the way in or out wasn't
-- seen, or the run is from before those were kept.
local kept = setmetatable({}, { __mode = "k" })
function Farm.Runs(d)
    local hist = d and d.farm and d.hist
    if type(hist) ~= "table" then return {} end
    local key, was = #hist .. " " .. tostring(hist[#hist]), kept[hist]
    if was and was.key == key and was.door == d.farm.door then return was.runs end
    local out, door = {}, d.farm.door or {}
    for _, h in ipairs(ns.Deeds.Hist(d)) do
        if h.farm then
            local secs = h.clk == Farm.DOORS and h.len or door[h.t]
            out[#out + 1] = { t = h.t, secs = secs and secs > 0 and secs or nil, n = h.n, kills = h.kills or 0, gold = h.gold or 0, farm = h.farm }
        end
    end
    kept[hist] = { key = key, door = d.farm.door, runs = out }
    return out
end

-- The time between a farm's runs, from leaving one to entering the next:
-- { [the next one's t] = seconds } and { [farm] = their sum }. Not the way to
-- the first run or what came after the last, and not where a way out wasn't
-- seen. runs: Farm.Runs; farms: their rows. The run you're in counts as entered.
function Farm.Gaps(runs, farms)
    local stop, last, gap, sum = {}, {}, {}, {}
    for _, f in ipairs(farms) do stop[f.t] = not f.on and f.stop or math.huge end
    local function In(r)
        local was = last[r.farm]
        if was and was.secs and r.t > was.t and r.t <= (stop[r.farm] or math.huge) then
            gap[r.t] = math.max(0, r.t - was.t - was.secs)
            sum[r.farm] = (sum[r.farm] or 0) + gap[r.t]
        end
        last[r.farm] = r
    end
    for _, r in ipairs(runs) do In(r) end
    local r = Run()              -- (no run of the record's until its first fight)
    if r and r.farm and last[r.farm] and r.t > last[r.farm].t then In(r) end
    return gap, sum
end

-- The quickest of them, { best, slow (runs), avg, n, need, mobs }, or nil. A run
-- cut short is no best: only those with as many bosses as you usually kill there
-- count (the commonest number; of two as common, the higher). Where that's none,
-- three quarters of the mobs you usually kill (the middle run's).
function Farm.Best(runs)
    local have, much, usual, most = {}, {}, 0, 0
    for _, r in ipairs(runs or {}) do
        if r.secs then have[#have + 1], much[r.n] = r, (much[r.n] or 0) + 1 end
    end
    if #have == 0 then return nil end
    for n, times in pairs(much) do if times > most or times == most and n > usual then usual, most = n, times end end
    local key, B = "n", { need = usual, n = 0, secs = 0 }
    if usual == 0 then
        local kills = {}
        for i, r in ipairs(have) do kills[i] = r.kills end
        table.sort(kills)
        key, B.mobs, B.need = "kills", true, math.max(1, math.ceil(kills[math.ceil(#kills / 2)] * 0.75))
    end
    for _, r in ipairs(have) do
        if r[key] >= B.need then
            B.n, B.secs = B.n + 1, B.secs + r.secs
            if not B.best or r.secs < B.best.secs then B.best = r end
            if not B.slow or r.secs > B.slow.secs then B.slow = r end
        end
    end
    if B.n == 0 then return nil end
    B.avg = B.secs / B.n
    return B
end
function Farm.Rule(B)
    if B.mobs then return ("Only runs with at least %d mobs count, three quarters of your usual here."):format(B.need) end
    return ("Only runs with at least %d %s count, your usual here."):format(B.need, B.need == 1 and "boss" or "bosses")
end

-- For the overlays: the best of dungeon id for run r, or for the next one. With
-- two halves in one instance (DungeonLore.HALVES), of the half r is in, or the
-- last run was. more: a run to count as well. Its rich: the most gold in a run.
function Farm.BestIn(id, r, more)
    local R, DL = Rec(), ns.DungeonLore
    local d = R and id and R.dg[id]
    if not (d and d.farm) then return nil end
    local runs, rich = Farm.Runs(d), nil
    if DL and DL.HALVES[id] then
        local up, two, names, all = d.upper or {}, nil, {}, runs
        for i, b in ipairs(r and r.bosses or {}) do names[i] = b.name end
        if #names > 0 then two = DL.RunHalf(id, names) == 2
        elseif all[#all] then two = up[all[#all].t] and true or false end
        runs = {}
        for _, x in ipairs(all) do
            if (up[x.t] and true or false) == two then
                runs[#runs + 1] = x
                if x.gold > (rich or 0) then rich = x.gold end
            end
        end
    else rich = Farm.Records(d.farm.farms).rich end
    if more then
        local with = { more }
        for _, x in ipairs(runs) do with[#with + 1] = x end
        runs = with
    end
    local B = Farm.Best(runs)
    if B then B.rich = rich end
    return B
end

-- The oldest line of a dungeon's history to let go: not the best run's.
function Farm.Spare(d)
    local B = d.farm and Farm.Best(Farm.Runs(d))
    return B and tostring(d.hist[1]):match("^%d+") == tostring(B.best.t) and 2 or 1
end

-- A run of a farm goes into the record (WriteRun): { t, secs (inside), len (on
-- the clock), gold, bosses = { { name, dur } }, up }.
function Farm.File(d, t, run)
    local e = Row(d, t)
    e.runs, e.secs = e.runs + 1, e.secs + run.secs
    if run.len > 0 then e.n, e.clk = e.n + 1, e.clk + run.len end
    if run.gold > (e.rich or 0) then e.rich, e.richT = run.gold, run.t end
    if run.up then e.up = e.up + 1 end
end
function Farm.BossTime(d, t, name, dur)
    Row(d, t)
    local b = d.farm.bfast
    if not b[name] or dur < b[name] then b[name] = dur end
end

-- Too many: the oldest goes, unless a record is its own.
local function Trim(list)
    while #list > KEEP do
        local r, at = Farm.Records(list), 1
        while at < #list and (list[at].t == r.hourT or r.richT and list[at].richT == r.richT) do at = at + 1 end
        table.remove(list, at)
    end
end

-- One half's farms of an instance with two (Deeds.Halves): a farm is where
-- most of its runs were.
function Farm.Half(F, i, Of)
    if type(F) ~= "table" then return nil end
    local out = { farms = {}, bfast = {}, door = F.door }
    for _, e in ipairs(F.farms or {}) do
        if ((e.up or 0) * 2 > (e.runs or 0) and 2 or 1) == i then out.farms[#out.farms + 1] = e end
    end
    for b, s in pairs(F.bfast or {}) do if (Of(b) or 1) == i then out.bfast[b] = s end end
    return #out.farms > 0 and out or nil
end

-- The farm going on as it stands, in a view of a record (Deeds.View); the
-- record itself isn't touched. on: it's this character's, and still going.
function Farm.Fold(V, R)
    local f = type(R.farm) == "table" and R.farm
    local d = f and f.id and V.dg[f.id]
    if not d or d.raid then return end
    if d == (R.dg or {})[f.id] then
        local new = {}
        for k, v in pairs(d) do new[k] = v end
        d, V.dg[f.id] = new, new
    end
    local F = { farms = {}, bfast = d.farm and d.farm.bfast or {}, door = d.farm and d.farm.door }
    for i, e in ipairs(d.farm and d.farm.farms or {}) do F.farms[i] = e end
    d.farm = F
    local e = Row(d, f.t)
    for i, x in ipairs(F.farms) do
        if x == e then
            local new = {}
            for k, v in pairs(e) do new[k] = v end
            new.on = R == Rec() and time() - f.last <= IDLE or nil
            new.gold, new.stop = f.gold, new.on and time() or f.last
            -- (the view has the run you're in among them)
            local r, log = R.open, d.log or {}
            local l = log[#log]
            new.done = new.runs - (l and l.open and l.farm == f.t and type(r) == "table" and Inside(r) and 1 or 0)
            F.farms[i] = new
        end
    end
end

-- The best gold an hour in dungeon id, the farm going on included.
function Farm.BestHour(id)
    local R = Rec()
    local d = R and ns.Deeds.View(R).dg[id]
    return Farm.Records(d and d.farm and d.farm.farms).hour
end

---------------------------------------------------------------- on and off

local function Say(e, name, why)
    local secs = math.max(0, e.stop - e.t)
    ns.Print(("%s %s: %d run%s in %s, %s, %s an hour."):format(why, name or "the dungeon", e.runs, e.runs == 1 and "" or "s",
        secs >= 3600 and ("%dh %02dm"):format(math.floor(secs / 3600), math.floor(secs / 60) % 60) or math.max(1, math.floor(secs / 60)) .. "m",
        Farm.Gold(e.gold), Farm.Gold(Farm.Hourly(e.gold, secs))))
end

local function Finish(stop, why)
    local f = db.farm
    if not f then return end
    Set(nil)
    ns.Deeds.Settle()
    local R, r = Rec(), Run()
    local going = r and r.farm == f.t
    local d = R and f.id and R.dg[f.id]
    if R and f.id and not d and going then   -- its first run here isn't over yet
        d = { name = f.name, runs = 0, kills = 0, deaths = 0, bosses = {}, first = r.t }
        R.dg[f.id] = d
    end
    local had = false
    for _, e in ipairs(d and d.farm and d.farm.farms or {}) do if e.t == f.t then had = true end end
    if d and (had or going or f.gold > 0) then
        local e = Row(d, f.t)
        e.gold, e.stop = f.gold, math.max(f.t, math.min(stop, time()))
        local said = { t = e.t, stop = e.stop, gold = e.gold, runs = e.runs + (going and 1 or 0) }
        Trim(d.farm.farms)
        Say(said, f.name, why)
    else ns.Print("Farming stopped. No dungeon was entered, so there is nothing to keep.") end
    Refresh()
end

-- The farm going on, or nil. One left alone too long ends here, as of its
-- last activity, before anything else can be counted into it.
function Farm.Now()
    local f = db and db.farm
    if not f then return nil end
    if time() - f.last > IDLE then
        Finish(f.last, "Farming ended by itself after half an hour with nothing going on.")
        return nil
    end
    return f
end

-- Is one going on? Only looks, and ends nothing.
function Farm.On() return db and db.farm and time() - db.farm.last <= IDLE or false end

-- A fight, some loot or a door. Not in a raid or a battleground.
function Farm.Touch()
    if not (db and db.farm) then return end
    local r = Run()
    if Inside(r) then if Raid(r) then return end
    elseif ns.S and ns.S.inInstance then return end
    local f = Farm.Now()
    if f then f.last = time() end
end

-- Loot Warpath counted, in run r or (nil) in the open world.
function Farm.Loot(copper, r)
    if not (db and db.farm) or r and Raid(r) then return end
    local f = Farm.Now()
    if f then f.gold, f.last = f.gold + copper, time() end
end

-- In at a dungeon's door: a new run, or back into the one still open.
function Farm.Entered(r, back)
    local f = Farm.Now()
    if not f or Raid(r) then return end
    if f.id and f.id ~= r.id then
        Finish(f.last, "Farming ended in")
        f = { t = back and time() or r.t, on = time(), gold = 0 }
        Set(f)
    end
    f.id, f.name, f.last = r.id, r.name, time()
    r.farm = r.farm or f.t
end

-- One run turned out to be two (Deeds, Cut). A farm that was started in the
-- second began with it, not with the first.
function Farm.Cut(was, new, farm)
    local f = db.farm
    if f and farm == f.t and not was.farm and was.t == f.t then
        f.t, f.gold = new.t, math.max(0, f.gold - (was.gold or 0) - (was.goods or 0))
        farm = f.t
    end
    new.farm = farm
end

function Farm.Start()
    if Farm.Now() then return end
    local r = Run()
    if not Inside(r) then r = nil end
    if Raid(r) or not r and ns.S and ns.S.inInstance then ns.Print("Farming is for dungeons.") return end
    local f = { t = time(), on = time(), last = time(), gold = 0 }
    if r then
        f.id, f.name = r.id, r.name
        if not r.farm then   -- (a run an earlier farm had stays that farm's)
            f.t, f.gold = r.t, (r.gold or 0) + (r.goods or 0)
            r.farm = f.t
        end
    end
    Set(f)
    ns.Print(r and ("Farming %s, counted from when you came in."):format(r.name or "this dungeon")
        or "Farming. The first dungeon you enter is the one.")
    Refresh()
end

function Farm.Stop()
    local f = Farm.Now()
    if not f then return end
    local r, R = Run(), Rec()
    local filed = false
    for _, e in ipairs(f.id and R and R.dg[f.id] and R.dg[f.id].farm and R.dg[f.id].farm.farms or {}) do if e.t == f.t then filed = true end end
    if f.id and not filed and time() - f.on <= OOPS then
        if r and r.farm == f.t then r.farm = nil end
        Set(nil)
        ns.Print("Farming stopped right away, so this stays a normal run.")
        Refresh()
        return
    end
    Finish(time(), "Farmed")
end
function Farm.Toggle() if Farm.Now() then Farm.Stop() else Farm.Start() end end
function Farm.MenuItem()
    return { text = Farm.Now() and "Stop farming" or "Start farming", func = Farm.Toggle }
end

---------------------------------------------------------------- copies entered

local function Yours()   -- could anyone but you reset it?
    local ok, grouped = pcall(function() return IsInGroup and IsInGroup() end)
    if not ok or not grouped then return true end
    local ok2, lead = pcall(function() return UnitIsGroupLeader and UnitIsGroupLeader("player") end)
    return ok2 and lead == true
end

local function Last(id)
    for i = #db.doors, 1, -1 do if db.doors[i].id == id then return db.doors[i] end end
end

-- A copy of a dungeon entered at t. new: known to be another one. Otherwise,
-- back in within half an hour of leaving one only you could have reset, and
-- didn't: it's the same (you went back for the loot after the last boss).
function Farm.Door(id, t, new)
    if not (db and db.doors) or ns.Deeds.IsRaid(id) then return end
    local e = Last(id)
    if e and not new and e.out and e.own and not e.gone and t - e.out <= IDLE and Yours() then e.out = nil return end
    table.insert(db.doors, { t = t, id = id })
    table.sort(db.doors, function(a, b) return a.t < b.t end)
    while db.doors[1] and time() - db.doors[1].t > 2 * HOUR do table.remove(db.doors, 1) end
end
function Farm.Left(id)
    local e = db and db.doors and Last(id)
    if e then e.out, e.own = time(), Yours() end
end
-- Is run r's copy, left behind, still there for sure? Farming, only you could
-- have reset it, and you haven't.
function Farm.Same(r)
    local f = Farm.On() and db.farm
    local e = f and r.farm == f.t and db.doors and Last(r.id)
    return e and e.out and e.own and not e.gone and Yours() or false
end
-- They were reset, or you left the group: the next one in is new.
function Farm.Gone()
    for _, e in ipairs(db and db.doors or {}) do e.gone = true end
end

-- How many copies of it you entered in the last hour, and when the first of
-- them stops counting.
function Farm.Hour(id)
    local n, first = 0, nil
    for _, e in ipairs(db and db.doors or {}) do
        if e.id == id and time() - e.t < HOUR then n, first = n + 1, first or e.t + HOUR end
    end
    return n, first
end

---------------------------------------------------------------- for the overlays

-- { t, secs, gold, hour, id, name, n, free } the farm going on; free: seconds
-- until the hour has room for one more.
function Farm.Live()
    local f = Farm.Now()
    if not f then return nil end
    local secs = math.max(0, time() - f.t)
    local n, first = 0, nil
    if f.id then n, first = Farm.Hour(f.id) end
    return { t = f.t, secs = secs, gold = f.gold, hour = Farm.Hourly(f.gold, secs), id = f.id, name = f.name,
        n = n, free = first and first - time() or nil }
end

-- Every boss killed in the farm going on: its finished runs, as the journal's
-- Farming tab has them, and the one still open. nil without a farm.
function Farm.Bosses()
    local f = Farm.Now()
    if not f then return nil end
    local r, R = Run(), Rec()
    local n = r and r.farm == f.t and #(r.bosses or {}) or 0
    for _, e in ipairs(Farm.Runs(f.id and R and R.dg[f.id] or nil)) do
        if e.farm == f.t then n = n + e.n end
    end
    return n
end

-- The run you're in, or the farm's last one: { here, secs (door to door), coin,
-- goods, gold, market, drops, new (the best time so far) }, or nil before its first.
function Farm.LastRun()
    local f = Farm.Now()
    if not f then return nil end
    local r, R = Run(), Rec()
    if r and r.farm == f.t and (Inside(r) or r.go or (r.gold or 0) + (r.goods or 0) > 0) then
        local v = ns.Deeds.Live()
        local here = Inside(r) and true or false
        local secs, new = here and v.elapsed or ns.Deeds.Clocked(r), nil
        if not here and r.go and not r.vague then
            local this = { t = r.t, secs = secs, n = #(r.bosses or {}), kills = r.kills or 0, gold = 0 }
            local B = Farm.BestIn(r.id, r, this)
            new = B and B.n > 1 and B.best == this or nil
        end
        return { here = here, secs = secs, new = new, coin = v.coin, goods = v.goods, gold = v.gold, market = v.market, drops = v.drops }
    end
    local d = f.id and R and R.dg[f.id]
    for i = #(d and d.log or {}), 1, -1 do
        local e = d.log[i]
        if e.farm == f.t then
            local B = Farm.BestIn(f.id)
            return { here = false, secs = d.farm and d.farm.door and d.farm.door[e.t] or e.len or 0, new = B and B.n > 1 and B.best.t == e.t or nil, coin = e.coin or 0, goods = e.goods or 0, gold = e.gold or 0, drops = e.drops }
        end
    end
end

-- "46g"; under a gold piece, its silver.
function Farm.Gold(c)
    c = math.floor(c or 0)
    if c >= 10000 then return math.floor(c / 10000 + 0.5) .. "g" end
    return c >= 100 and math.floor(c / 100) .. "s" or c .. "c"
end

-- At login and after a /reload, before any run is opened or closed: the farm
-- in the character's file and the one in its record are the same table again.
function Farm.Login()
    Set(db.farm)
    -- the farm runs saved before test30 ran from first fight to last boss, but
    -- their rows have the way in and out too: kept apart, once
    local R = Rec()
    for _, d in pairs(R and R.dg or {}) do
        if d.farm and not d.farm.door then
            d.farm.door = {}
            for _, e in ipairs(d.log or {}) do if e.farm and e.door then d.farm.door[e.t] = e.door end end
        end
    end
    Farm.Now()
end

ns.OnBind(function()
    db = ns.db
    if type(db.farm) ~= "table" or type(db.farm.t) ~= "number" then db.farm = nil
    else
        local f = db.farm
        f.last, f.on, f.gold = f.last or f.t, f.on or f.t, f.gold or 0
    end
    if type(db.doors) ~= "table" then
        -- the first time: the doors of the last hour are among the deeds
        db.doors = {}
        for _, d in ipairs(db.deeds or {}) do
            if d.k == "run" and d.dg and time() - d.t < HOUR and not ns.Deeds.IsRaid(d.dg) then db.doors[#db.doors + 1] = { t = d.t, id = d.dg } end
        end
    end
end)
