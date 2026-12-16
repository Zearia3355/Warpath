-- Warpath: Path
-- The way you went, kept with each campaign so it can be replayed at any age
-- (docs/design/replay.md). The trail on the map (z.strokes, z.runs) is a
-- display: it goes after 24 hours, flights and corpse runs sooner if their
-- "kept for" says so. This copy doesn't follow any of those settings.
--
-- Campaign keys (all optional; a campaign from before this has none):
--   path   { v = 1, "<stroke>", ... } oldest first, one string a stroke
--   trips  { { t, spellID }, ... }    hearthstone and teleport casts
--   other  { { t, z, x, y, how }, ... } deaths no enemy player had a hand in
--
-- A stroke, in LogPack's numbers: map, mode (0 on foot, 1 ghost, 2 flight),
-- seconds from the campaign's start (signed), x and y (0-4095 of the map),
-- then for each further point the change in x, in y, and the seconds since
-- the point before. A pause is two points with time between them.
local ADDON, ns = ...
local S = ns.S
local P, WorldXY, Secret = ns.LogPack, ns.WorldXY, ns.Secret
local cur = ns.cur

local db
ns.OnBind(function() db = ns.db end)

local Path = { VERSION = 1, CAP = 60000, TRIPS = 60, OTHER = 100 }
ns.Path = Path

local SCALE = 4095
local TOL_YD = 6        -- how far the kept line may stray from the walked one
local PAUSE = 6         -- seconds between points that count as standing still
local MODES = { g = 1, f = 2 }
local NAMES = { [1] = "g", [2] = "f" }
local floor, concat = math.floor, table.concat

-- A map's width in yards; 4000 when the game can't say.
local widths = {}
local function Width(mapID)
    local w = widths[mapID]
    if not w then
        local ax, ay = WorldXY(mapID, 0.25, 0.5)
        local bx, by = WorldXY(mapID, 0.75, 0.5)
        w = ax and bx and 2 * math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) or 0
        if w < 50 then w = 4000 end
        widths[mapID] = w
    end
    return w
end

Path.Width = Width

-- Which points of a stroke to keep: the ends, both ends of every pause, and
-- whatever the line needs to stay within TOL_YD (Douglas-Peucker).
local function Keep(s, mapID)
    local n = #s / 2
    local keep, stack = { [1] = true, [n] = true }, {}
    local ts = s.ts
    local from = 1
    for i = 2, n do
        local pause = ts and ts[i] and ts[i - 1] and ts[i] - ts[i - 1] > PAUSE
        if pause then
            keep[i - 1], keep[i] = true, true
            stack[#stack + 1] = { from, i - 1 }
            from = i
        end
    end
    stack[#stack + 1] = { from, n }
    local tol = (TOL_YD / Width(mapID)) ^ 2
    while #stack > 0 do
        local q = table.remove(stack)
        local a, b = q[1], q[2]
        local ax, ay = s[2 * a - 1], s[2 * a]
        local dx, dy = s[2 * b - 1] - ax, s[2 * b] - ay
        local len2, worst, at = dx * dx + dy * dy, tol, nil
        for i = a + 1, b - 1 do
            local px, py = s[2 * i - 1] - ax, s[2 * i] - ay
            local d = len2 == 0 and px * px + py * py or (px * dy - py * dx) ^ 2 / len2
            if d > worst then worst, at = d, i end
        end
        if at then
            keep[at] = true
            stack[#stack + 1] = { a, at }
            stack[#stack + 1] = { at, b }
        end
    end
    return keep, n
end

local function Grid(v) return math.max(0, math.min(SCALE, floor(v * SCALE + 0.5))) end

function Path.Pack(s, mapID, start)
    local keep, n = Keep(s, mapID)
    local out = { P.U(mapID), P.U(MODES[s.k] or 0), P.S(s.t - start) }
    local px, py, pt
    for i = 1, n do
        if keep[i] then
            local x, y = Grid(s[2 * i - 1]), Grid(s[2 * i])
            -- without per-point times (never, since 3.7), spread them evenly
            local t = s.ts and (s.ts[i] or s.ts[#s.ts]) or (n > 1 and (s.e - s.t) * (i - 1) / (n - 1) or 0)
            t = math.max(pt or 0, floor(t))
            if not px then
                out[#out + 1] = P.U(x) .. P.U(y)
                t = 0
            else
                out[#out + 1] = P.S(x - px) .. P.S(y - py) .. P.U(t - pt)
            end
            px, py, pt = x, y, t
        end
    end
    return concat(out)
end

-- One packed stroke back: { map, k, t, e, pts = { x, y, t, ... } }, or nil
-- if it's damaged. Times are the clock's.
function Path.Unpack(rec, start)
    if type(rec) ~= "string" then return nil end
    local map, i = P.RU(rec, 1)
    if not map then return nil end
    local mode, dt, x, y
    mode, i = P.RU(rec, i)
    if not mode or mode > 2 then return nil end
    dt, i = P.RS(rec, i)
    if not dt then return nil end
    x, i = P.RU(rec, i)
    if not x then return nil end
    y, i = P.RU(rec, i)
    if not y then return nil end
    local t = start + dt
    local pts, first = { x / SCALE, y / SCALE, t }, t
    while i <= #rec do
        local dx, dy, d
        dx, i = P.RS(rec, i)
        if not dx then return nil end
        dy, i = P.RS(rec, i)
        if not dy then return nil end
        d, i = P.RU(rec, i)
        if not d then return nil end
        x, y, t = x + dx, y + dy, t + d
        if x < 0 or y < 0 or x > SCALE or y > SCALE then return nil end
        pts[#pts + 1], pts[#pts + 2], pts[#pts + 3] = x / SCALE, y / SCALE, t
    end
    return { map = map, k = NAMES[mode], t = first, e = t, pts = pts }
end

local function Add(c, s, mapID)
    if not c or not c.start or #s < 2 then return end
    local p = c.path
    if not p then p = { v = Path.VERSION } c.path = p end
    if p.v ~= Path.VERSION then return end -- a later release's: leave it alone
    p[#p + 1] = Path.Pack(s, mapID, c.start)
    local size = 0
    for _, rec in ipairs(p) do size = size + #rec end
    while size > Path.CAP and #p > 1 do size = size - #table.remove(p, 1) end
end

-- A stroke is finished (Record.lua, before the trail's copy is thinned).
function Path.Closed(s, mapID)
    if db and mapID then Add(db.campaign, s, mapID) end
end

-- Logging out or reloading: the stroke being walked is never closed, so it
-- goes in as it stands. The next session starts a new one.
function Path.Flush()
    if db and cur.stroke and cur.map then Add(db.campaign, cur.stroke, cur.map) end
end

-- A campaign's whole way, oldest first. The open campaign's includes the
-- stroke being walked.
function Path.Read(c)
    local out = {}
    if not c then return out end
    if c.path and c.path.v == Path.VERSION then
        for _, rec in ipairs(c.path) do
            local s = Path.Unpack(rec, c.start)
            if s then out[#out + 1] = s end
        end
    end
    if db and c == db.campaign and cur.stroke and cur.map and #cur.stroke >= 2 then
        out[#out + 1] = Path.Unpack(Path.Pack(cur.stroke, cur.map, c.start), c.start)
    end
    return out
end

function Path.Has(c) return c and c.path and c.path.v == Path.VERSION and #c.path > 0 or false end

-- Once, on the first login with this file: campaigns still inside the
-- trail's 24 hours get their way from it. Runs before the trail is pruned.
function Path.Backfill()
    if not db or db.pathFrom then return end
    db.pathFrom = time()
    local all = { db.campaign }
    for _, c in ipairs(db.campaigns or {}) do all[#all + 1] = c end
    local strokes = {}
    for mapID, z in pairs(db.maps or {}) do
        for _, list in ipairs({ z.strokes or {}, z.runs or {} }) do
            for _, s in ipairs(list) do
                if s.t and s.e and #s >= 2 then strokes[#strokes + 1] = { s, mapID } end
            end
        end
    end
    table.sort(strokes, function(a, b) return a[1].t < b[1].t end)
    for _, c in ipairs(all) do
        if not c.path and c.start and c.stop then
            for _, q in ipairs(strokes) do
                if q[1].t >= c.start and q[1].t <= c.stop then Add(c, q[1], q[2]) end
            end
        end
    end
end

-- A death with no enemy player in it: a fall, a creature, drowning.
function Path.Other(m, mapID)
    local c = db and db.campaign
    if not c or not m then return end
    c.other = c.other or {}
    c.other[#c.other + 1] = { t = m[3], z = mapID, x = m[1], y = m[2], how = m.how, cause = m.cause }
    if #c.other > Path.OTHER then table.remove(c.other, 1) end
end

-- How you got somewhere, when a spell took you: the Hearthstone, Astral
-- Recall, Teleport: Moonglade and the mages' six. Boats, zeppelins, portals
-- and summons are read from the path itself.
local TRIP = { [8690] = true, [556] = true, [18960] = true, [3561] = true, [3562] = true, [3563] = true,
    [3565] = true, [3566] = true, [3567] = true }
function Path.Cast(unit, spell)
    if unit ~= "player" or Secret(spell) or not TRIP[spell] or S.inInstance then return end
    local c = db and db.campaign
    if not c then return end
    c.trips = c.trips or {}
    c.trips[#c.trips + 1] = { time(), spell }
    if #c.trips > Path.TRIPS then table.remove(c.trips, 1) end
end

local ev = CreateFrame("Frame")
if ev.RegisterUnitEvent then ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player") end
ev:SetScript("OnEvent", function(_, _, unit, _, spell) pcall(Path.Cast, unit, spell) end)
