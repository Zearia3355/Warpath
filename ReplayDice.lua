-- Warpath: ReplayDice
-- A drop you and somebody else both rolled Need on (Joe, 2026-12-22): a die
-- for everyone who was there. They tumble in, those who never rolled a number
-- show the game's coin or its pass sign, and the numbers land from the lowest
-- to the highest, so nobody knows who won until the last one. With more than
-- five there, the five best step forward and the rest fade behind them.
--
-- Yours has to be found at a glance, without reading a name (Joe): it alone is
-- gold, a size bigger, ringed in light, under your own map arrow, in the
-- middle of the front row whatever you rolled, and it never dims.
local ADDON, ns = ...
local C = ns.C
local Plan, D, H = ns.ReplayPlan, ns.ReplayDraw, ns.ReplayHud

local Dice = {}
ns.ReplayDice = Dice

local W, ART = D.W, D.ART
local C01, Rnd, Take, Done, Box, Pool, Hex = D.C01, D.Rnd, D.Take, D.Done, D.Box, D.Pool, D.Hex
local Ease, Mix = Plan.Ease, Plan.Mix
local floor, ceil, sin, abs, exp, min, max = math.floor, math.ceil, math.sin, math.abs, math.exp, math.min, math.max

local FRONT = 5                  -- how many keep the front row
local QUALITY = 3                -- greens and worse aren't worth the show
local FRONT_R, MINE, BACK_R = 62, 1.2, 27
local FRONT_Y = 325               -- the front row's height
-- Seconds by the wall clock at every speed (ReplayRead.lua): between two
-- numbers of the front row, before the last one, and how long they all stand
-- once it's down (Joe, 2026-12-28: he had to go back and pause on it)
local BEAT, HUSH, STAND, EACH = 0.55, 0.4, 2.6, 0.25
local SIGN = { greed = "Interface\\Buttons\\UI-GroupLoot-Coin-Up", pass = "Interface\\Buttons\\UI-GroupLoot-Pass-Up" }

---------------------------------------------------------------------------
-- Who rolled what, and when each die lands
---------------------------------------------------------------------------

-- the first name, or all of it when that says little ("The Daedra")
local function Short(name)
    local first = name:match("^%S+") or name
    return #first <= 3 and name or first
end
local function Id(d) return type(d.item) == "string" and tonumber(d.item:match("item:(%d+)")) or nil end

-- One drop's dice, or nil when it wasn't fought over: you and somebody else
-- both on Need, for something rare or better. d: a drop as Deeds.lua keeps it.
function Dice.Plan(d)
    if type(d) ~= "table" or type(d.all) ~= "table" or d.kind ~= "need" or not d.roll or (d.q or 0) < QUALITY then return nil end
    local who, me, needs = {}, nil, 0
    for _, s in ipairs(d.all) do
        local name, class, roll, kind = tostring(s):match("^(.-);(.-);(.-);(.*)$")
        if name then
            local p = { n = Short(name), full = name, c = class:upper(), kind = kind, r = kind == "need" and tonumber(roll) or nil }
            if p.r then needs = needs + 1 end
            if p.r and not me and ns.IsMe(name) then me, p.me = p, true end
            who[#who + 1] = p
        end
    end
    if not me or needs < 2 then return nil end
    local n, seed = #who, (Id(d) or 1) % 97
    -- lowest first; the winner last, should two have the same number
    local num = {}
    for i, p in ipairs(who) do p.i = i if p.r then num[#num + 1] = p end end
    local function Won(p) return d.me and p.me or not d.me and p.full == d.winner end
    table.sort(num, function(a, b)
        if a.r ~= b.r then return a.r < b.r end
        local wa, wb = Won(a) and 1 or 0, Won(b) and 1 or 0
        if wa ~= wb then return wa < wb end
        return a.i < b.i
    end)
    local win = num[#num]
    for i, p in ipairs(num) do p.best = i > #num - FRONT p.front = p.best end
    if n <= FRONT then for _, p in ipairs(who) do p.front = true end end
    me.front = true
    -- thrown in any order, so where a die lies says nothing about its number
    local thrown = {}
    for i, p in ipairs(who) do
        p.lag, p.side = Rnd(seed + i) * 0.2, Rnd(seed + i + 50) < 0.5 and -1 or 1
        p.sort = Rnd(seed * 3 + i * 7)
        p.at = 0.8 + Rnd(seed + i + 20) * 0.12
        thrown[i] = p
    end
    table.sort(thrown, function(a, b) return a.sort < b.sort end)
    local low, at = 0, 1.0
    for _, p in ipairs(num) do if not p.best then p.at, low = at, low + 1 at = at + 0.11 end end
    local go = low > 0 and at - 0.11 + 0.05 or 1.0 -- the front row steps forward
    if low > 0 then at = at + 0.15 end
    for _, p in ipairs(num) do
        if p.best then
            if p == win then at = at + HUSH end
            p.at, at = at, at + BEAT
        end
    end
    -- the heap they land in, then the front row (you in its middle) and the rest behind
    local front, back = {}, {}
    for _, p in ipairs(thrown) do
        if p.front then if not p.me then front[#front + 1] = p end else back[#back + 1] = p end
    end
    table.insert(front, floor(#front / 2) + 1, me)
    local gap = #front == 2 and 250 or min(180, 850 / (#front - 1))
    for j, p in ipairs(front) do p.x, p.y = W / 2 + (j - (#front + 1) / 2) * gap, FRONT_Y end
    if #back > 0 then
        local rows = ceil(#back / 9)
        local per, step = ceil(#back / rows), min(62, 130 / rows)
        for j, p in ipairs(back) do
            local row = floor((j - 1) / per)
            local k = min(per, #back - row * per)
            p.x, p.y = W / 2 + ((j - 1) % per - (k - 1) / 2) * 92 + (row % 2) * 23, 118 + row * step
            p.r2 = min(BACK_R, step * 0.44)
        end
    end
    if n <= FRONT then
        for _, p in ipairs(who) do p.hx, p.hy, p.hr = p.x, p.y, FRONT_R end
    else
        local cols = n <= 21 and min(7, ceil(n / ceil(n / 7))) or 9
        local rows = ceil(n / cols)
        local sx, sy = min(132, 900 / cols), min(118, 354 / rows)
        for j, p in ipairs(thrown) do
            local row = floor((j - 1) / cols)
            local k = min(cols, n - row * cols)
            p.hx = W / 2 + ((j - 1) % cols - (k - 1) / 2) * sx + (Rnd(seed + j + 70) - 0.5) * 20
            p.hy = (rows == 1 and 330 or 300) + (row - (rows - 1) / 2) * sy + (Rnd(seed + j + 90) - 0.5) * 16
            p.hr = min(47, sx * 0.36, sy * 0.4)
        end
    end
    return { who = who, me = me, win = win, go = go, won = win.at, L = win.at + STAND + EACH * #front, id = Id(d), link = d.item, q = d.q,
        n = d.item:match("%[(.-)%]") or "Loot" }
end

-- The dice of the drop with this id among a run's drops, by your own roll when it's known.
function Dice.Of(drops, id, roll)
    for _, d in ipairs(drops or {}) do
        if id and Id(d) == id and (not roll or d.roll == roll) then
            local p = Dice.Plan(d)
            if p then return p end
        end
    end
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local V = {}
Dice.V = V

-- A level of dice: light, the bright edge of yours, the die, what's on it.
local function Level(parent, lv)
    local f = CreateFrame("Frame", nil, parent)
    f:SetAllPoints(parent)
    f:SetFrameLevel(lv)
    local l = { f = f, plate = Pool(f, "tex", "BACKGROUND", -1), glow = Pool(f, "tex", "BACKGROUND", 0, "ADD"), rim = Pool(f, "tex", "BORDER", 0),
        die = Pool(f, "tex", "ARTWORK", 0), sign = Pool(f, "tex", "ARTWORK", 1) }
    l.wf = CreateFrame("Frame", nil, f)
    l.wf:SetAllPoints(f)
    l.wf:SetFrameLevel(lv + 1)
    l.words = Pool(l.wf, "word")
    l.words.make = H.NewWord
    l.all = { l.plate, l.glow, l.rim, l.die, l.sign, l.words }
    return l
end

-- stage: the replay's; L: the level its first frame takes (it uses six).
function Dice.Build(stage, L)
    V.root = CreateFrame("Frame", nil, stage)
    V.root:SetAllPoints(stage)
    V.root:SetFrameLevel(L)
    V.back, V.front, V.top = Level(V.root, L), Level(V.root, L + 2), Level(V.root, L + 4)
    V.root:Hide()
end

local function Put(pool, file, x, y, w, h, r, g, b, a, rot)
    if a <= 0.004 then return end
    local t = Take(pool)
    t:SetTexture(file)
    t:SetTexCoord(0, 1, 0, 1)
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
local function Say(l, text, x, y, size, color, a, k)
    if a <= 0.004 then return end
    local on, pool = H.V.on, H.V.pool
    H.V.on, H.V.pool = l.wf, l.words
    H.Say(text, x, y + size * 0.34, size, color, a, k or 1, "c", nil, "THICKOUTLINE")
    H.V.on, H.V.pool = on, pool
end

local GOLD, WHITE = "#ffd100", "#ffffff"
local MY = { 1, 0.80, 0.16 }
-- a class's colour, held back a little: only your die is gold and bright
local function Class(p)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.c]
    local r, g, b = cc and cc.r or 0.8, cc and cc.g or 0.8, cc and cc.b or 0.8
    local grey = (r + g + b) / 3 * 0.8
    return Mix(r, grey, 0.28) * 0.88, Mix(g, grey, 0.28) * 0.88, Mix(b, grey, 0.28) * 0.88
end
local function ClassHex(p)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[p.c]
    return cc and ("#%02x%02x%02x"):format(floor(cc.r * 255 + 0.5), floor(cc.g * 255 + 0.5), floor(cc.b * 255 + 0.5)) or "#efe2c2"
end
local function Spin(u, seed) return floor(Rnd(floor(u * 22) * 7 + seed * 13) * 100) + 1 end

-- One die, t seconds in.
local function Die(o, p, t, al, dy, fx)
    if t < p.lag then return end
    local done, mine = t >= p.at, p.me
    local a = C01((t - p.lag) / (0.8 - p.lag * 0.6))
    if not fx then a = 1 end
    local x = p.hx + p.side * (1 - Ease(a)) * 420
    local y = p.hy - abs(sin(a * 7.854)) * (1 - a) * 130
    local r, rot, alpha = p.hr, p.side * (1 - Ease(a)) * 10.5, 1
    if p.r and not done and fx then rot = rot + 0.24 * sin(t * 26 + p.i) * Ease(a) end
    local cr, cg, cb
    if mine then cr, cg, cb = MY[1], MY[2], MY[3] else cr, cg, cb = Class(p) end
    local l = V.back
    local e = t - o.won
    if not p.front then
        local g = Ease((t - p.at - 0.08) / 0.45)
        x, y, r, alpha = Mix(x, p.x, g), Mix(y, p.y, g), Mix(r, p.r2, g), 1 - 0.58 * g
        cr, cg, cb = Mix(cr, 0.47, 0.35 * g), Mix(cg, 0.44, 0.35 * g), Mix(cb, 0.39, 0.35 * g)
    else
        local g = Ease((t - o.go) / 0.4)
        x, y, r, l = Mix(x, p.x, g), Mix(y, p.y, g), Mix(r, FRONT_R, g), V.front
        if e >= 0 and p == o.win then
            l = V.top
            r = r * 1.32 * (1 + (fx and 0.3 * exp(-e * 9) or 0))
        elseif e >= 0 and not mine then
            local q = Ease(e * 3)
            r = r * (1 - 0.1 * q)
            cr, cg, cb = cr * (1 - 0.38 * q), cg * (1 - 0.38 * q), cb * (1 - 0.38 * q)
        elseif done and p.r and fx then
            r = r * (1 + 0.22 * exp(-(t - p.at) * 11))
        end
    end
    y = y + dy
    alpha = alpha * al
    if mine then
        r = r * (p == o.win and e >= 0 and 1 or MINE)
        if l == V.front then l = V.top end
    end
    if p == o.win and e >= 0 then
        Put(l.glow, C.TEX_DOT, x, y, r * 4.4, r * 4.4, 1, 0.78, 0.25, al * (0.4 + 0.6 * exp(-e * 4)))
    end
    local s = r * 2.6 -- the picture has room round the die
    if mine then
        -- a ring of light, a bright edge, and your own arrow pointing at it
        Put(l.glow, C.TEX_DOT, x, y, r * 3.6, r * 3.6, 1, 0.74, 0.18, 0.55 * alpha)
        Put(l.glow, ART .. "ring", x, y, r * 2.75, r * 2.75, 1, 0.86, 0.4, 0.9 * alpha)
        Put(l.rim, ART .. "die-edge", x, y, s * 1.09, s * 1.09, 1, 0.97, 0.8, alpha, rot)
        Put(l.sign, ART .. "arrow", x, y - r * 1.5 - (fx and 4 * abs(sin(t * 5)) or 0), 40, 40, 1, 1, 1, alpha * Ease((t - 0.35) * 5), -1.5708)
    end
    Put(l.die, ART .. "die", x, y, s, s, cr, cg, cb, alpha, rot)
    if p.r then
        Say(l, tostring(done and p.r or Spin(t, p.i + 3)), x, y + r * 0.09, 40, WHITE, alpha, r * 0.66 / 40)
    elseif done and SIGN[p.kind] then
        Put(l.sign, SIGN[p.kind], x, y + r * 0.06, r * 0.72, r * 0.72, 1, 1, 1, alpha)
    end
    if p.front and done then
        Say(l, mine and "You" or p.n, x, y + r + (mine and 24 or 22), mine and 27 or 22, mine and GOLD or ClassHex(p),
            al * Ease((t - p.at) * 6) * Ease((t - o.go) / 0.4 + (#o.who <= FRONT and 1 or 0)))
    end
end

-- The dice at t seconds, SH the stage's height. Returns nothing; Dice.Hide
-- puts them away.
function Dice.Draw(o, t, SH, fx)
    V.root:Show()
    V.on = true
    local al = Ease(t / 0.15) * Ease((o.L - t) / 0.25)
    V.al = al
    local dy = (SH - 668) * 0.6
    for _, p in ipairs(o.who) do if p ~= o.win and not p.me then Die(o, p, t, al, dy, fx) end end
    if o.win ~= o.me then Die(o, o.me, t, al, dy, fx) end
    Die(o, o.win, t, al, dy, fx)
    -- what it's for, and whose it is
    local r, g, b = Hex(H.LootHex(o.q, o.link))
    local y, ia = 508 + dy, al * Ease(t * 4)
    local size = min(30, 30 * 700 / max(1, H.Width(o.n, 30)))
    local w = H.Width(o.n, size)
    Put(V.back.plate, ART .. "band", W / 2, y + 26, max(w + 60, 380) * 1.5, 150, 0.063, 0.039, 0.024, 0.86 * ia)
    local ix = W / 2 - w / 2 - 14
    Square(V.back.rim, ix, y, 55, 0.07, 0.04, 0.02, ia)
    Square(V.back.rim, ix, y, 51, r, g, b, ia)
    local icon = Put(V.back.die, H.Icon(o), ix, y, 46, 46, 1, 1, 1, ia)
    if icon then icon:SetTexCoord(0.07, 0.93, 0.07, 0.93) end
    Say(V.back, o.n, W / 2 + 24, y, size, H.LootHex(o.q, o.link), ia)
    local e = t - o.won
    if e >= 0 then
        local mine = o.win.me
        Say(V.back, mine and "YOU WON" or o.win.n:upper() .. " WON", W / 2, y + 52, 28, mine and GOLD or ClassHex(o.win), al * Ease(e * 5),
            fx and 1 + 0.8 * exp(-e * 11) or 1)
    end
end

-- How much of the stage the dice have this tick: the counts and the names in
-- its corners make way.
function Dice.Covered() return V.on and V.al or 0 end

-- Once a tick, after everything has drawn: clear what this one didn't use.
function Dice.Tick()
    if not V.root then return end
    for _, l in ipairs({ V.back, V.front, V.top }) do for _, p in ipairs(l.all) do Done(p) end end
    if not V.on then V.root:Hide() end
    V.on = nil
end
