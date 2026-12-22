-- Warpath: ReplayInside
-- A dungeon run in the replay (Joe, 2026-12-21, "Into the Map"): the door
-- opens on a painting of the place, which becomes the dungeon's own floor
-- map; your arrow and your group run it from room to room in the order the
-- bosses fell; each boss shows only as they fall, with a pause for what they
-- dropped; and it folds back into the door. ReplayPlaces.lua has the rooms.
--
-- A run the rooms don't cover keeps the card (ReplayHud.lua, Deed).
local ADDON, ns = ...
local C = ns.C
local Plan, D, H, Places = ns.ReplayPlan, ns.ReplayDraw, ns.ReplayHud, ns.ReplayPlaces

local I = {}
ns.ReplayInside = I

local W, MAPH, ART = D.W, 668, D.ART
local C01, Rnd, Take, Done, Box, Pool = D.C01, D.Rnd, D.Take, D.Done, D.Box, D.Pool
local Clamp, Ease, Mix = Plan.Clamp, Plan.Ease, Plan.Mix
local floor, sin, cos, exp, min, max, sqrt = math.floor, math.sin, math.cos, math.exp, math.min, math.max, math.sqrt
local atan2, abs = math.atan2, math.abs
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local DOT = "   \194\183   "
local GOLD, CREAM, LAST = "#ffd100", "#efe2c2", "#ffb21e"

local function Out(v) return 1 - (1 - C01(v)) ^ 3 end

---------------------------------------------------------------------------
-- When everything happens, in seconds from the door
---------------------------------------------------------------------------

-- Corners cut twice, and how far along each point is.
local function Smooth(p)
    for _ = 1, 2 do
        local o = { p[1] }
        for i = 2, #p do
            local a, b = p[i - 1], p[i]
            if i > 2 then o[#o + 1] = { Mix(a[1], b[1], 0.22), Mix(a[2], b[2], 0.22) } end
            if i < #p then o[#o + 1] = { Mix(a[1], b[1], 0.78), Mix(a[2], b[2], 0.78) } end
        end
        if #p > 1 then o[#o + 1] = p[#p] end
        p = o
    end
    local far = { 0 }
    for i = 2, #p do far[i] = far[i - 1] + sqrt((p[i][1] - p[i - 1][1]) ^ 2 + (p[i][2] - p[i - 1][2]) ^ 2) end
    p.far = far
    return p
end

-- The point f (0 to 1) of the way along p: x, y, the way it faces, and the
-- index of the point it's heading for.
local function Along(p, f)
    if #p < 2 then return p[1][1], p[1][2], 0, 1 end
    local far = p.far
    local d, i = far[#p] * C01(f), 2
    while i < #p and far[i] < d do i = i + 1 end
    local a, b = p[i - 1], p[i]
    local q = C01((d - far[i - 1]) / max(1e-6, far[i] - far[i - 1]))
    return Mix(a[1], b[1], q), Mix(a[2], b[2], q), atan2(b[2] - a[2], b[1] - a[1]), i
end
-- how much of a way is behind you, f of its time in
local function Stride(f) return Ease(f) * 0.6 + 0.4 * f end

-- The painting is open at OPEN and turns into the map from TURN; you set off
-- at INTRO. After the last boss's pause: the whole floor (BACK seconds to pull
-- back), how it ended, and home (FOLD). Longer at both ends, Joe 2026-12-22.
local OPEN, TURN, INTRO = 0.5, 2.6, 3.2
local BACK, FOLD, TAIL = 0.9, 0.8, 4.7

-- What a boss dropped that's worth a look, best first, four at most: rare or
-- better, anything won on Need, and greens you could wear or learn. Tokens
-- and reagents rolled on Greed stay out, as they do from the toasts.
local GEAR = { [2] = true, [4] = true, [9] = true } -- weapon, armour, recipe
local function Loot(e, boss, name)
    local out = {}
    for i, d in ipairs(e.drops or {}) do
        local id = type(d.item) == "string" and tonumber(d.item:match("item:(%d+)"))
        if id and d.boss and (d.boss == boss or d.boss == name) then
            local info, class = C_Item and C_Item.GetItemInfoInstant or GetItemInfoInstant, nil
            if info then class = select(6, info(id)) end
            local q = d.q or 0
            if q >= 3 or d.wkind == "need" or (q == 2 and GEAR[class or 0]) then
                out[#out + 1] = { id = id, link = d.item, q = d.q, n = d.item:match("%[(.-)%]") or "Loot", me = d.me,
                    who = d.winner, class = d.wclass, roll = d.wroll, how = d.wkind,
                    sort = q * 1000 + (d.me and 100 or 0) + (d.wkind == "need" and 50 or 0) - i }
            end
        end
    end
    table.sort(out, function(a, b) return a.sort > b.sort end)
    for i = #out, 5, -1 do out[i] = nil end
    return out
end

-- How long you stand over a boss before moving on: longer with loot, a
-- little shorter in a long run.
local function Pause(n, loot)
    return (n > 6 and 0.6 or 0.8) + (#loot > 0 and (n > 6 and 0.6 or 0.8) + 0.1 * #loot or 0)
end

-- What a run shows, or nil when a boss of it has no room on the maps.
function I.Plan(e)
    local place = e.dg and Places.BY[e.dg]
    if not place or #e.bosses == 0 then return nil end
    local n, seg, raw = #e.bosses, {}, 0
    local function Push(s)
        seg[#seg + 1] = s
        raw = raw + (s.d or 0)
    end
    local DL = ns.DungeonLore
    local at, lx, ly, lf
    local loot, shown = {}, {}
    if place.lead then
        local p = {}
        for i = 2, #place.lead, 2 do p[#p + 1] = { place.lead[i], place.lead[i + 1] } end
        lf, lx, ly = place.lead[1], p[#p][1], p[#p][2]
        Push({ t = "go", f = lf, p = Smooth(p), d = 0.5 })
    end
    local names = {}
    for i, b in ipairs(e.bosses) do
        local name = b.n or "?"
        local room = Places.Room(place, name)
        if not room and DL and DL.CanonicalBoss then
            name = DL.CanonicalBoss(e.dg, e.n, name) or name
            room = Places.Room(place, name)
        end
        if not room then return nil end
        names[i] = name
        local pts, moved = Places.Route(place, at, room)
        local long = 0
        for j = 2, #pts do long = long + sqrt((pts[j][1] - pts[j - 1][1]) ^ 2 + (pts[j][2] - pts[j - 1][2]) ^ 2) end
        local p = Smooth(pts)
        if lf and (moved or not at) then
            Push({ t = "fly", f = room.f, from = lf, x = lx, y = ly, p = p, set = lf ~= room.f and 0.45 or 0.3 })
        end
        Push({ t = "go", f = room.f, p = p, d = Clamp(long / (n < 4 and 620 or 760), 0.16, 1.5) })
        loot[i] = Loot(e, b.n, name)
        for _, d in ipairs(loot[i]) do shown[d.id] = true end
        seg[#seg + 1] = { t = "kill", f = room.f, p = p, b = i, x = room.x, y = room.y, d = 0, hold = Pause(n, loot[i]) }
        at, lf, lx, ly = room, room.f, room.x, room.y
    end
    -- a short run is walked, a long one goes quicker between its bosses
    local k = min(1.05, 2.05 / raw + 0.42)
    local v = INTRO
    for _, s in ipairs(seg) do
        s.d = s.set or s.hold and (s.b < n and s.hold or 0) or s.d * k
        s.a = v
        v = v + s.d
        s.z = v
    end
    -- the floors in turn, and the bosses
    local vis, kills = {}, {}
    for _, s in ipairs(seg) do
        local l = vis[#vis]
        if not l or l.f ~= s.f then
            vis[#vis + 1] = { f = s.f, a = s.a, z = s.z, from = l and l.f, d = l and s.d or 0 }
        else
            l.z = s.z
        end
        if s.t == "kill" then
            kills[#kills + 1] = { a = s.a, f = s.f, x = s.x, y = s.y, name = names[s.b], up = names[s.b]:upper(),
                face = Places.Face(place, names[s.b]), last = s.b == n, hold = s.hold, loot = loot[s.b] }
        end
    end
    -- what each stay on a floor covers: one still shot frames all of it
    for _, l in ipairs(vis) do
        local b = { 1e9, 1e9, -1e9, -1e9 }
        for _, s in ipairs(seg) do
            if s.a >= l.a and s.z <= l.z and s.f == l.f then
                for _, q in ipairs(s.p) do
                    b[1], b[2], b[3], b[4] = min(b[1], q[1]), min(b[2], q[2]), max(b[3], q[1]), max(b[4], q[2])
                end
            end
        end
        l.box = b
    end
    -- how it ends: cleared, or as far as you got
    local wing, clear
    if DL and DL.ActiveWing then
        local _, w = DL.ActiveWing(e.dg, e.n, names)
        wing = w
    end
    for _, name in ipairs(names) do
        if DL and DL.IsEnd and DL.IsEnd(e.dg, e.n, name) then clear = true end
    end
    local bits = { n == 1 and "1 boss" or n .. " bosses", H.Span(max(60, e.stop - e.t)) }
    if (e.deaths or 0) > 0 then bits[3] = e.deaths == 1 and "1 fall" or e.deaths .. " falls" end
    local done = v + kills[n].hold -- the last pause is over
    return { place = place, seg = seg, vis = vis, kills = kills, n = n, last = v, done = done, L = done + TAIL, k = k, shown = shown,
        title = (e.n or "A dungeon"):upper(), stop = (wing or e.n or "The dungeon"):upper() .. (clear and " CLEARED" or ""),
        sum = table.concat(bits, DOT), who = e.who or {} }
end

-- Your group's classes on the run that began at t, and what dropped, from
-- the run's own log.
function I.Log(dg, t)
    local rec = ns.Deeds and ns.Deeds.Rec and ns.Deeds.Rec()
    local d = rec and rec.dg and rec.dg[dg]
    for _, r in ipairs(d and d.log or {}) do
        if r.t == t then
            local out = {}
            for _, m in ipairs(r.party or {}) do
                if m.name ~= ns.myName and m.name ~= ns.myFull then
                    out[#out + 1] = ((m.class or "?"):upper():gsub(" ", ""))
                end
            end
            return out, r.drops
        end
    end
end

-- Where you are at v: x, y, which way you face, and whether you're between
-- two parts of the same floor.
local function You(p, v)
    local c
    for _, s in ipairs(p.seg) do
        if s.a > v then break end
        c = s
    end
    if not c then return Along(p.seg[1].p, 0) end
    local f = C01((v - c.a) / max(1e-6, c.d))
    if c.t == "go" then return Along(c.p, Stride(f)) end
    if c.t == "kill" then return Along(c.p, 1) end
    if c.from ~= c.f then return Along(c.p, 0) end
    local q, s0 = Ease(f), c.p[1]
    return Mix(c.x, s0[1], q), Mix(c.y, s0[2], q), atan2(s0[2] - c.y, s0[1] - c.x), nil, true
end
I.You = You

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local V = {}
I.V = V

-- A frame that fills its parent, with everything a floor needs to draw.
local function Canvas(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(lv)
    local c = { f = f }
    c.case = Pool(f, "line", "BACKGROUND", 0)
    c.ink = Pool(f, "line", "BACKGROUND", 1)
    c.band = Pool(f, "tex", "BACKGROUND", 2)
    c.dots = Pool(f, "tex", "BORDER", 0)
    c.me = Pool(f, "tex", "BORDER", 2)
    c.glow = Pool(f, "tex", "ARTWORK", -2, "ADD")
    c.back = Pool(f, "tex", "ARTWORK", 0)
    c.face = Pool(f, "face")
    c.face.make = function(on)
        local t = on:CreateTexture(nil, "ARTWORK", nil, 1)
        t.round = on:CreateMaskTexture()
        t.round:SetTexture(C.TEX_STEP, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        t:AddMaskTexture(t.round)
        return t
    end
    c.rim = Pool(f, "tex", "ARTWORK", 2)
    c.plate = Pool(f, "tex", "ARTWORK", 4)
    c.item = Pool(f, "tex", "ARTWORK", 5)
    c.top = Pool(f, "tex", "OVERLAY", 0, "ADD")
    c.wf = CreateFrame("Frame", nil, f)
    c.wf:SetAllPoints(f)
    c.wf:SetFrameLevel(lv + 1)
    c.words = Pool(c.wf, "word")
    c.words.make = H.NewWord
    c.all = { c.case, c.ink, c.band, c.dots, c.me, c.glow, c.back, c.face, c.rim, c.plate, c.item, c.top, c.words }
    return c
end

-- A floor: its map in twelve pieces, and a canvas over it.
local function View(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(lv)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(f)
    bg:SetColorTexture(0.45, 0.34, 0.17, 1) -- parchment, so no dark line between two pieces
    local sheet = CreateFrame("Frame", nil, f)
    sheet:SetSize(W, MAPH)
    sheet:SetFrameLevel(lv + 1)
    local tiles = {}
    for i = 1, 12 do
        tiles[i] = D.Tile(sheet, nil, (i - 1) % 4, floor((i - 1) / 4), 256, 256, W, MAPH)
    end
    local c = Canvas(f, lv + 2)
    c.root, c.sheet, c.tiles = f, sheet, tiles
    f:Hide()
    return c
end

-- The painting in its brass frame, and the dark behind it.
local RIMS = { { 11, 0.086, 0.051, 0.024 }, { 8.5, 0.478, 0.353, 0.157 }, { 5.5, 0.851, 0.678, 0.333 }, { 2.5, 0.478, 0.353, 0.157 } }
local PW, PH, PY = 790, 486, 300
local function Scene(parent, lv)
    local dim = parent:CreateTexture(nil, "BACKGROUND")
    dim:SetAllPoints(parent)
    dim:SetColorTexture(0.04, 0.024, 0.012, 1)
    local f = CreateFrame("Frame", nil, parent)
    f:SetFrameLevel(lv)
    for i, r in ipairs(RIMS) do
        local t = f:CreateTexture(nil, "BACKGROUND", nil, i)
        t:SetPoint("TOPLEFT", f, "TOPLEFT", -r[1], r[1])
        t:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", r[1], -r[1])
        t:SetColorTexture(r[2], r[3], r[4], 1)
    end
    local pic = f:CreateTexture(nil, "BORDER")
    pic:SetAllPoints(f)
    f:Hide()
    return { f = f, pic = pic, dim = dim, glow = Pool(f, "tex", "ARTWORK", 0, "ADD") }
end

-- stage: the replay's; L: the level its first frame takes (it uses twelve).
function I.Build(stage, L)
    V.stage = stage
    V.root = CreateFrame("Frame", nil, stage)
    V.root:SetAllPoints(stage)
    V.root:SetFrameLevel(L)
    V.edge = CreateFrame("Frame", nil, V.root) -- the dark rim of the sheet as it opens
    V.edge:SetFrameLevel(L)
    local t = V.edge:CreateTexture(nil, "BACKGROUND")
    t:SetAllPoints(V.edge)
    t:SetColorTexture(0.078, 0.039, 0.016, 0.8)
    V.box = CreateFrame("Frame", nil, V.root)
    V.box:SetFrameLevel(L + 1)
    if V.box.SetClipsChildren then V.box:SetClipsChildren(true) end
    V.now, V.next = View(V.box, L + 2), View(V.box, L + 6)
    V.scene = Scene(V.root, L + 10)
    V.over = Canvas(V.root, L + 10)
    V.root:Hide()
end

local function SetFloor(c, place, f)
    if c.place == place and c.floor == f then return end
    c.place, c.floor = place, f
    for i, t in ipairs(c.tiles) do t:SetTexture(Places.Tile(place, f, i), nil, nil, "TRILINEAR") end
end

---------------------------------------------------------------------------
-- Drawing kit
---------------------------------------------------------------------------

local function Put(pool, file, x, y, w, h, r, g, b, a, rot)
    if a <= 0.004 then return end
    local t = Take(pool)
    t:SetTexture(file)
    t:SetVertexColor(r, g, b, C01(a))
    t:SetRotation(rot or 0)
    Box(t, pool.f, x, y, w, h)
    return t
end

local function Square(pool, x, y, s, r, g, b, a)
    local t = Take(pool)
    t:SetColorTexture(r, g, b, C01(a))
    t:SetVertexColor(1, 1, 1, 1)
    Box(t, pool.f, x, y, s, s)
end

local function Say(c, text, x, y, size, color, a, k)
    local on, pool = H.V.on, H.V.pool
    H.V.on, H.V.pool = c.wf, c.words
    H.Say(text, x, y + size * 0.34, size, color, a, k, "c", nil, "THICKOUTLINE")
    H.V.on, H.V.pool = on, pool
end

-- A boss's portrait in a round gold rim. r: half its width; dead: 0 to 1.
local function Medal(c, kill, x, y, r, dead, a)
    a = C01(a)
    if a <= 0.004 then return end
    local s = r * 2.25
    local lit = 1 - 0.2 * dead
    Put(c.back, ART .. "medal", x, y, s, s, lit, lit, lit, a):SetTexCoord(0, 0.5, 0, 1)
    local t = Take(c.face)
    t:SetTexture(kill.face or SKULL)
    if kill.face then
        -- the middle of the portrait (128 x 64), its shoulders past the rim
        t:SetTexCoord(0.156, 0.742, 0, 1)
        Box(t, c.face.f, x, y + s * 0.069, s * 1.1, s * 0.9375)
    else
        t:SetTexCoord(0, 1, 0, 1)
        Box(t, c.face.f, x, y, s * 0.525, s * 0.525)
    end
    Box(t.round, c.face.f, x, y, s * 0.85, s * 0.85)
    if t.SetDesaturation then t:SetDesaturation(0.8 * dead) else t:SetDesaturated(dead > 0.5) end
    t:SetVertexColor(lit, lit, lit, a)
    Put(c.rim, ART .. "medal", x, y, s, s, lit, lit, lit, a):SetTexCoord(0.5, 1, 0, 1)
end

local function Ring(c, x, y, r, col, a)
    Put(c.glow, ART .. "ring", x, y, r * 2, r * 2, col[1], col[2], col[3], a)
end
local function Glow(c, x, y, r, col, a)
    Put(c.glow, C.TEX_DOT, x, y, r * 2, r * 2, col[1], col[2], col[3], a)
end

local function Slash(c, x, y, l, rot, a)
    if a < 0 or a > 0.34 then return end
    local s, f = Out(a / 0.09), 1 - Ease((a - 0.1) / 0.24)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.085 * (1 + f * 0.4), 1, 0.94, 0.8, f, -rot)
    Put(c.top, ART .. "slash", x, y, l * s, l * 0.05, 1, 1, 1, f, -rot)
end

-- What a kill sets loose, a seconds after it: light, a ring, and the
-- place's own (souls rising, a bell's rings).
local BELL = { 1, 0.75, 0.43 }
local function Burst(c, place, x, y, a, k, seed)
    if a < 0 or a > 1.3 then return end
    local col = place.glow
    Ring(c, x, y, (16 + 74 * Out(a / 0.45)) * k, col, 0.8 * (1 - Ease(a / 0.5)))
    Glow(c, x, y, 62 * k * (1 + a), col, 0.75 * (1 - Ease(a / 0.4)))
    if place.fx == "soul" then
        for i = 0, 2 do
            local t = a - 0.05 - i * 0.07
            if t > 0 then
                local px = x + sin(t * 5 + i * 2.1 + seed) * 11 * k + (i - 1) * 9 * k
                local py = y - 10 * k - t * (80 + i * 18) * k
                local f = (1 - Ease(t / 1.05)) * 0.8
                for j = 0, 4 do
                    Glow(c, px - sin(t * 5 - j * 0.35 + i * 2.1 + seed) * 1.5 * k * j, py + j * 7 * k,
                        (9 - j * 1.3) * k, col, f * (1 - j * 0.18))
                end
            end
        end
    elseif place.fx == "bell" then
        for i = 0, 2 do
            local t = a - i * 0.16
            if t > 0 then Ring(c, x, y, (20 + 150 * Out(t / 0.9)) * k, BELL, 0.5 * (1 - Ease(t / 0.8)) * (1 - i * 0.22)) end
        end
    end
end

local function Crit(a, fx) return fx and 1 + 1.1 * exp(-a * 12) or 1 end

-- What a boss dropped springs out of them into a row under (or, low on the
-- map, over) them; the best of it is named, and who won it.
local function Drops(c, kill, x, y, a, al, fx, up, under)
    local list, sz = kill.loot, 46
    if #list == 0 or a < 0.38 or al <= 0 then return end
    local r = kill.last and 48 or 36
    local ry = up and y - r - 84 or y + r + (under and 82 or 38) -- under: their name is there
    local best = list[1]
    local wide = max(H.Width(best.n, 23), #list * (sz + 10), 170) + 90
    local mid = Clamp(x, wide / 2, W - wide / 2)
    -- dark behind it all, or blue and green names are lost on the parchment
    Put(c.plate, ART .. "band", mid, up and ry - 26 or ry + 28, wide, 142, 0.063, 0.039, 0.024, 0.86 * al * Ease((a - 0.38) * 7))
    for i, d in ipairs(list) do
        local ia = a - 0.38 - (i - 1) * 0.1
        if ia > 0 then
            local q = fx and Out(ia / 0.2) or 1
            local s = sz * (fx and 0.4 + 0.6 * q + 0.35 * exp(-ia * 12) * q or 1)
            local ix, iy = Mix(x, mid + (i - 1 - (#list - 1) / 2) * (sz + 10), q), Mix(y, ry, q)
            local cr, cg, cb = D.Hex(H.LootHex(d.q, d.link))
            Glow(c, ix, iy, s * 1.1, { cr, cg, cb }, al * (0.25 + (fx and 0.7 * exp(-ia * 4) or 0)))
            Square(c.plate, ix, iy, s + 9, 0.07, 0.04, 0.02, al)
            Square(c.plate, ix, iy, s + 5, cr, cg, cb, al)
            local t = Put(c.item, H.Icon(d), ix, iy, s, s, 1, 1, 1, al)
            if t then t:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
        end
    end
    local d, ta = best, a - 0.5
    if ta > 0 then
        local ty = up and ry - 68 or ry + 45
        Say(c, d.n, mid, ty, 23, H.LootHex(d.q, d.link), al * Ease(ta * 8), fx and 1 + 0.6 * exp(-ta * 12) or 1)
        local cc = not d.me and RAID_CLASS_COLORS and RAID_CLASS_COLORS[d.class or ""]
        local how = d.roll and (DOT .. (d.how == "greed" and "Greed " or "Need ") .. d.roll) or ""
        if d.me or d.who then
            Say(c, (d.me and "Yours" or d.who) .. how, mid, ty + 24, 17,
                d.me and GOLD or cc and ("#%02x%02x%02x"):format(cc.r * 255, cc.g * 255, cc.b * 255) or CREAM, al * Ease(ta * 8))
        end
    end
end

---------------------------------------------------------------------------
-- A floor at v
---------------------------------------------------------------------------

local function Trail(c, p, v, f, X, Y, z)
    local w = 4.2 * z / max(1, z * 0.8)
    for _, s in ipairs(p.seg) do
        if s.a > v then break end
        if s.t == "go" and s.f == f and #s.p > 1 then
            local ex, ey, _, n = Along(s.p, Stride(C01((v - s.a) / max(1e-6, s.d))))
            for i = 2, n do
                local a, b = s.p[i - 1], s.p[i]
                local x1, y1 = X + a[1] * z, Y + a[2] * z
                local x2, y2 = X + (i == n and ex or b[1]) * z, Y + (i == n and ey or b[2]) * z
                for q = 1, 2 do
                    local l = Take(q == 1 and c.case or c.ink)
                    l:SetStartPoint("TOPLEFT", c.f, x1, -y1)
                    l:SetEndPoint("TOPLEFT", c.f, x2, -y2)
                    l:SetThickness(q == 1 and w + 3 or w)
                    if q == 1 then l:SetColorTexture(0.165, 0.051, 0.024, 1) else l:SetColorTexture(0.824, 0.212, 0.118, 1) end
                end
            end
        end
    end
end

-- The shot for a stay on a floor: as close as shows every room you go to
-- there, clear of the bar. It doesn't move (Joe 2026-12-22: the camera
-- chasing the arrow from boss to boss was jarring).
local function Shot(l, SH)
    local b, top, foot = l.box, 96, 126
    local z = Clamp(min((W - 240) / max(1, b[3] - b[1]), (SH - top - foot) / max(1, b[4] - b[2])), 1, 1.6)
    local X = Clamp(W / 2 - (b[1] + b[3]) / 2 * z, W - W * z, 0)
    local Y = Clamp((SH + top - foot) / 2 - (b[2] + b[4]) / 2 * z, SH - 46 - MAPH * z, 0)
    return z, X, Y
end
I.Shot = Shot

local function DrawFloor(c, p, v, vis, SH, alpha, fx)
    SetFloor(c, p.place, vis.f)
    c.root:ClearAllPoints()
    c.root:SetPoint("TOPLEFT", V.box, "TOPLEFT", 0, 0)
    c.root:SetSize(W, SH)
    c.root:SetAlpha(alpha)
    c.root:Show()
    local n = p.n
    local t0 = vis.a + vis.d * 0.98
    local t1 = max(t0, min(vis.z - 1e-3, p.last))
    local z, X, Y = Shot(vis, SH)
    -- once it's over, back to see the whole floor
    local far = Ease((v - p.done) / BACK)
    z, X, Y = Mix(z, 1, far), Mix(X, 0, far), Mix(Y, 0, far)
    c.sheet:SetScale(z)
    c.sheet:ClearAllPoints()
    c.sheet:SetPoint("TOPLEFT", c.root, "TOPLEFT", X / z, -Y / z)
    Trail(c, p, v, vis.f, X, Y, z)
    -- your group behind you, then you
    for i = #p.who, 1, -1 do
        local lag = (0.04 + 0.035 * (i % 7) + 0.0192 * i) * max(0.8, p.k)
        local x, y, _, _, fly = You(p, Clamp(v - lag, t0, t1))
        local al = fly and 0.35 or 1
        local an, rr = Rnd(i * 3) * 6.283, (7 + Rnd(i) * 7) * 1.5
        x, y = X + x * z + cos(an) * rr, Y + y * z + sin(an) * rr
        local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.who[i]]
        Put(c.dots, C.TEX_STEP, x, y, 10.8, 10.8, 0.07, 0.04, 0.02, al)
        Put(c.dots, C.TEX_STEP, x, y, 7.8, 7.8, cc and cc.r or 0.8, cc and cc.g or 0.8, cc and cc.b or 0.8, al)
    end
    if v < p.last + 0.25 then
        local x, y, r, _, fly = You(p, Clamp(v, t0, t1))
        Put(c.me, ART .. "arrow", X + x * z, Y + y * z, 38, 38, 1, 1, 1, fly and 0.35 or 1, -r)
    end
    -- the fallen stay in their rooms
    for i, k in ipairs(p.kills) do
        if k.a > v then break end
        if k.f == vis.f then
            local a, x, y = v - k.a, X + k.x * z, Y + k.y * z
            local big, small = k.last and 48 or n < 4 and 38 or 33, k.last and 28 or n < 4 and 24 or 20
            local set = Ease((a - k.hold) / 0.3) -- the pause over, they stay behind
            if fx then Burst(c, p.place, x, y, a, k.last and 1.875 or 1.25, i) end
            Medal(c, k, x, y, Mix(big, small, set) * (1 + 0.2 * far) * (fx and 1 + 0.7 * exp(-a * 16) or 1), k.last and 0 or set, 1)
            if fx then
                Slash(c, x, y, k.last and 250 or 160, -0.62 + ((i - 1) % 2) * 1.15, a)
                if k.last then Slash(c, x, y, 250, 0.6, a - 0.1) end
            end
            local al = 1 - Ease((a - k.hold + 0.18) / 0.16) -- gone before you leave
            if al > 0 then
                local up = k.last and 78 or 56
                local ny = y - up
                local under = ny < 26
                if under then ny = y + up end
                local size = k.last and 34 or 25
                local half = H.Width(k.up, size) / 2 + 12
                local left = ny < 195 and 216 or 0 -- clear of the running count
                local nx = Clamp(x, left + half, W - half)
                Say(c, k.up, nx, ny, size, k.last and LAST or GOLD, al,
                    min(Crit(a, fx), min(nx - left, W - nx) / half)) -- never past the edge as it lands
                Drops(c, k, x, y, a, al, fx, y + 185 > SH - 46, under)
            end
        end
    end
end

---------------------------------------------------------------------------
-- A tick
---------------------------------------------------------------------------

local function Clean()
    for _, c in ipairs({ V.now, V.next, V.over }) do
        for _, pool in ipairs(c.all) do Done(pool) end
    end
end

local function Fold(f, s, a, x, y, w, h)
    f:SetScale(s)
    f:SetSize(w, h)
    f:ClearAllPoints()
    f:SetPoint("CENTER", V.stage, "TOPLEFT", x / s, -y / s)
    f:SetAlpha(a)
end

-- Run e at v seconds from its door, which is at dx, dy on the stage.
function I.Draw(e, v, dx, dy, SH, fx)
    local p = e.trip
    V.root:Show()
    -- the painting opens out of the door, then grows into the map
    local sc, pic = p.place.scene, V.scene
    local o, q = Out(v / OPEN), Ease((v - TURN) / 0.5)
    local pw, ph = Mix(PW * Mix(0.02, 1, o), W, q), Mix(PH * Mix(0.35, 1, Out(o * 1.6)), SH, q)
    local pa = C01(o * 3) * (1 - Ease((q - 0.3) / 0.7))
    pic.dim:SetAlpha(0.5 * o * (1 - q))
    pic.f:SetShown(pa > 0.004)
    if pa > 0.004 then
        local px, py = Mix(Mix(dx, W / 2, o), W / 2, q), Mix(Mix(dy, PY, o), SH / 2, q)
        pic.f:SetSize(pw, ph)
        pic.f:ClearAllPoints()
        pic.f:SetPoint("CENTER", V.root, "TOPLEFT", px, -py)
        pic.f:SetAlpha(pa)
        -- as much of the picture as the frame shows, drawing slowly nearer
        local near = 1.02 + 0.05 * v + 0.25 * q
        local kx = PW * near / (sc.r - sc.l) -- stage units to one of the picture's
        local cu, cv, hu, hv = (sc.l + sc.r) / 2, (sc.t + sc.b) / 2, pw / 2 / kx, ph / 2 / kx
        hu, hv = min(hu, (sc.r - sc.l) / 2), min(hv, (sc.b - sc.t) / 2)
        pic.pic:SetTexture(Places.Painting(p.place))
        pic.pic:SetTexCoord((cu - hu) / 512, (cu + hu) / 512, (cv - hv) / 512, (cv + hv) / 512)
        local gx, gy = pw / 2 / hu, ph / 2 / hv
        for i = 1, #sc.fires, 3 do
            local x, y = (sc.fires[i] - cu) * gx, (sc.fires[i + 1] - cv) * gy
            if abs(x) < pw / 2 - 20 and abs(y) < ph / 2 - 20 then
                local fl = 0.5 + sc.flicker * (0.25 * sin(v * 7.3 + i) + 0.2 * sin(v * 17 + i * 2))
                Put(pic.glow, C.TEX_DOT, pw / 2 + x, ph / 2 + y, sc.fires[i + 2] * 2, sc.fires[i + 2] * 2,
                    sc.light[1], sc.light[2], sc.light[3], 0.6 * fl)
            end
        end
    end
    Done(pic.glow)
    -- the map: over the painting's place as that fades, home to the door at the end
    local open = 1 - Ease((v - (p.L - FOLD)) / FOLD)
    local s, a, mx, my
    if v < INTRO then
        s, a, mx, my = pw / W, Ease(q / 0.35), W / 2, Mix(PY, SH / 2, q)
    else
        s, a, mx, my = Mix(0.04, 1, open), C01(open * 4), Mix(dx, W / 2, open), Mix(dy, SH / 2, open)
    end
    Fold(V.edge, s, a, mx, my, W + 14, SH + 10)
    Fold(V.box, s, a, mx, my, W, SH)
    V.edge:SetShown(v >= INTRO and open < 1)
    local i = 1
    while p.vis[i + 1] and v >= p.vis[i + 1].a do i = i + 1 end
    local c = p.vis[i]
    if c.from and v < c.a + c.d then
        -- another floor: one still fades into the next
        DrawFloor(V.now, p, c.a - 1e-3, p.vis[i - 1], SH, 1, fx)
        DrawFloor(V.next, p, v, c, SH, Ease((v - c.a) / c.d), fx)
    else
        DrawFloor(V.now, p, v, c, SH, 1, fx)
        V.next.root:Hide()
        if p.vis[i + 1] then SetFloor(V.next, p.place, p.vis[i + 1].f) end -- ready before it's needed
    end
    -- the name as you go in; how it ended, once it has
    local low = SH - 46
    o = V.over
    local g, ta = p.place.glow, v - 0.28
    if ta > 0 then
        local pale = ("#%02x%02x%02x"):format(floor(255 * Mix(g[1], 1, 0.35)), floor(255 * Mix(g[2], 1, 0.35)),
            floor(255 * Mix(g[3], 1, 0.35)))
        Say(o, p.title, W / 2, PY - PH / 2 + 62, 40, pale, Ease(ta * 8) * (1 - Ease((v - TURN - 0.1) / 0.25)), Crit(ta, fx))
    end
    local ea = v - p.done - 0.7
    if ea > 0 then
        local go = 1 - Ease((v - p.L + FOLD + 0.1) / 0.3)
        local many = p.n > 4
        Put(o.band, ART .. "band", W / 2, low - (many and 84 or 62), 980, many and 190 or 130, 0.063, 0.039, 0.024,
            Ease(ea * 8) * go * 0.92)
        if many then
            local gap = min(56, 820 / p.n)
            for j, k in ipairs(p.kills) do
                local ka = ea - (j - 1) * 0.025
                if ka > 0 then
                    Medal(o, k, W / 2 + (j - 1 - (p.n - 1) / 2) * gap, low - 126,
                        gap * 0.44 * (fx and 1 + 0.5 * exp(-ka * 14) or 1), 0, go * Ease(ka * 10))
                end
            end
        end
        Say(o, p.stop, W / 2, low - 78, 38, GOLD, Ease(ea * 8) * go, Crit(ea, fx))
        Say(o, p.sum, W / 2, low - 44, 19, CREAM, Ease((ea - 0.12) * 6) * go)
    end
    Clean()
end

-- Is a run on show (its map covers the world's)?
function I.Shown() return V.root ~= nil and V.root:IsShown() end

function I.Hide()
    if not I.Shown() then return end
    Clean()
    V.now.root:Hide()
    V.next.root:Hide()
    V.root:Hide()
end
