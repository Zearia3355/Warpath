-- Warpath: FilmDraw
-- Your film's picture (docs/how-it-works.md, "Your film"): the sky, the bar's
-- life line, the map's pins and every kind of scene. Drawn afresh each tick
-- from the plan (FilmPlan.lua) and the film's clock, W.t, so any moment can be
-- jumped to. The map under it is the replay's (ReplayDraw.lua); the page at
-- the end is FilmEnd.lua.
local ADDON, ns = ...
local C, W = ns.C, ns.Film
local D, H, Plan = ns.ReplayDraw, ns.ReplayHud, ns.ReplayPlan
local floor, sin, cos, exp, min, max, abs, pi, sqrt, acos, atan2 = math.floor, math.sin, math.cos, math.exp, math.min, math.max, math.abs, math.pi, math.sqrt, math.acos, math.atan2
local WW, Take, Box, Done, Pool, Rnd, C01 = D.W, D.Take, D.Box, D.Done, D.Pool, D.Rnd, D.C01
local Ease, Mix, Clamp = Plan.Ease, Plan.Mix, Plan.Clamp
local Say, Slam = H.Say, H.Slam
local ART = D.ART
local FILM = "Interface\\AddOns\\" .. ADDON .. "\\Art\\film\\" -- its own little pictures
local LAND = FILM .. "land\\" -- each land's outline
local SH, HOLD = W.SH, W.HOLD
local OUT = "THICKOUTLINE"
local GOLD, INK, DIM = "#ffd100", "#efe2c2", "#b6a582"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local FOOT, SKYH = 645, 98
W.FOOT, W.SKYH = FOOT, SKYH
local Places, Inside = ns.ReplayPlaces, ns.ReplayInside
local Comma, Plural, Day, Zone, DgName, Num, At = W.Comma, W.Plural, W.Day, W.Zone, W.DgName, W.Num, W.At
local ShotAt, StopAt, TimeAt, DayAt = W.ShotAt, W.StopAt, W.TimeAt, W.DayAt
local V = { lands = {}, used = {} }
W.V = V
local U, S = 0, nil -- the film second and the plan being drawn

---------------------------------------------------------------------------
-- Drawing kit: textures kept from tick to tick, told only what has changed
---------------------------------------------------------------------------
local X0, Y0, K = 0, 0, 1
local function X(x) return X0 + x * K end
local function Y(y) return Y0 + y * K end
local POOLS = { "bg", "mul", "add", "mid", "plate", "icon", "over", "face", "top", "foot", "foot2", "foot3", "foot4", "h0", "h1", "h2", "h3", "h4", "h5", "h6", "h7", "hg" }

function W.Build(stage, L)
    if V.f then return end
    local function Layer(lv)
        local f = CreateFrame("Frame", nil, stage)
        f:SetAllPoints(stage)
        f:SetFrameLevel(L + lv)
        f:Hide()
        return f
    end
    -- over the map: the scenes; then what rises off it, under and over the raised lands; the foot; the words
    local f, lo, land, h, g, words = Layer(26), Layer(27), Layer(28), Layer(29), Layer(30), Layer(31)
    V.stage, V.f, V.lo, V.land, V.h, V.g, V.wf, V.lv = stage, f, lo, land, h, g, words, L + 28
    V.layers = { f, lo, land, h, g, words }
    V.bg = Pool(f, "tex", "BACKGROUND", 0)
    V.mul = Pool(f, "tex", "BACKGROUND", 3)
    V.add = Pool(f, "tex", "BACKGROUND", 5, "ADD")
    V.mid = Pool(f, "tex", "BORDER", 0)
    V.plate = Pool(f, "tex", "ARTWORK", 0)
    V.icon = Pool(f, "tex", "ARTWORK", 3)
    V.over = Pool(f, "tex", "ARTWORK", 5)
    V.face = Pool(f, "tex", "ARTWORK", 6)
    V.top = Pool(f, "tex", "OVERLAY", 0, "ADD")
    V.h0 = Pool(lo, "tex", "ARTWORK", 0)
    V.h1 = Pool(lo, "tex", "ARTWORK", 1)
    for i = 2, 5 do V["h" .. i] = Pool(h, "tex", "ARTWORK", i) end
    V.hg = Pool(h, "tex", "ARTWORK", 5)
    V.h6 = Pool(h, "tex", "OVERLAY", 0, "ADD")
    V.h7 = Pool(h, "tex", "OVERLAY", 2)
    V.foot = Pool(g, "tex", "BACKGROUND", 0)
    V.foot2 = Pool(g, "tex", "BORDER", 0)
    V.foot3 = Pool(g, "tex", "ARTWORK", 0)
    V.foot4 = Pool(g, "tex", "OVERLAY", 0)
    V.words = Pool(words, "word")
    V.words.make = H.NewWord
end

local function Set(p, file, x, y, w, h, r, g, b, a, l, rr, t, bt, turn)
    local P = V[p]
    local q = Take(P)
    if q.file ~= file then
        q:SetTexture(file)
        q.file = file
    end
    if q.l ~= l or q.r ~= rr or q.t ~= t or q.b ~= bt or q.turn ~= turn then
        if q.turn and q.turn ~= 0 then q:SetRotation(0) end
        q:SetTexCoord(l, rr, t, bt)
        if turn ~= 0 then q:SetRotation(turn) end
        q.l, q.r, q.t, q.b, q.turn = l, rr, t, bt, turn
    end
    if q.x ~= x or q.y ~= y or q.w ~= w or q.h ~= h then
        Box(q, P.f, x, y, w, h)
        q.x, q.y, q.w, q.h = x, y, w, h
    end
    if q.cr ~= r or q.cg ~= g or q.cb ~= b or q.ca ~= a then
        q:SetVertexColor(r, g, b, a)
        q.cr, q.cg, q.cb, q.ca = r, g, b, a
    end
    return q
end
local function Tex(p, file, x, y, w, h, r, g, b, a, l, rr, t, bt, turn)
    return Set(p, file, x, y, w, h, r or 1, g or 1, b or 1, C01(a or 1), l or 0, rr or 1, t or 0, bt or 1, turn or 0)
end
local WHITE = "Interface\\Buttons\\WHITE8X8"
local function Rect(p, x, y, w, h, r, g, b, a, turn) return Set(p, WHITE, x, y, w, h, r, g, b, C01(a), 0, 1, 0, 1, turn or 0) end
local function Glow(p, x, y, s, r, g, b, a) if a > 0.004 then return Tex(p, C.TEX_DOT, x, y, s, s, r, g, b, a) end end
local function Disc(p, x, y, s, r, g, b, a) return Tex(p, C.TEX_STEP, x, y, s, s, r, g, b, a) end
local widths = {}
local function Width(text, size) -- measured once
    local l = widths[size]
    if not l then l = {} widths[size] = l end
    local w = l[text]
    if not w then w = H.Width(text, size) l[text] = w end
    return w
end
local function ClassRGB(c)
    local r, g, b
    if c and ns.Book then r, g, b = ns.Book.GameColor(c) end
    if not r then return 0.94, 0.89, 0.76 end
    return r, g, b
end
local function HexOf(r, g, b) return ("#%02x%02x%02x"):format(floor(r * 255 + .5), floor(g * 255 + .5), floor(b * 255 + .5)) end
local function ClassIcon(c, x, y, s, a)
    Rect("plate", x, y, s + 4, s + 4, 0.05, 0.03, 0.02, a)
    if c then Tex("icon", "Interface\\Icons\\ClassIcon_" .. c, x, y, s, s, 1, 1, 1, a, .07, .93, .07, .93)
    else Say("?", x, y, floor(s * 0.8), INK, a) end
end
-- a land's own art, cut out along its border, middle x, y; false when the client has none
local function LandAt(z, x, y, w, h, a)
    local l = V.lands[z]
    if l == nil then
        l = D.Land(V.land, V.lv, z, LAND .. z) or false
        V.lands[z] = l
    end
    if not l then return Tex("h1", LAND .. z, x, y, w, h, 0.72, 0.6, 0.4, a) end
    local sc = max(0.001, w / l.LW)
    if l.x ~= x or l.y ~= y or l.sc ~= sc then
        l.f:SetScale(sc)
        l.f:ClearAllPoints()
        l.f:SetPoint("TOPLEFT", V.land, "TOPLEFT", (x - w / 2) / sc, -(y - h / 2) / sc)
        l.x, l.y, l.sc = x, y, sc
    end
    if l.a ~= a then l.f:SetAlpha(C01(a)) l.a = a end
    if not l.on then l.f:Show() l.on = true end
    V.used[z] = true
end
-- the land's art asked for ahead of time (Film.lua): made and put away
function W.WarmLand(z)
    if V.lands[z] == nil then
        local l = D.Land(V.land, V.lv, z, LAND .. z) or false
        if l then l.f:Hide() end
        V.lands[z] = l
    end
end
-- both continents, small: middle x, y, w wide
local function World(x, y, w, a)
    local m = V.mini
    if not m then
        m = CreateFrame("Frame", nil, V.stage)
        m:SetFrameLevel(V.lv)
        m:SetSize(176, 110)
        if m.SetClipsChildren then m:SetClipsChildren(true) end
        local sea = m:CreateTexture(nil, "BACKGROUND")
        sea:SetAllPoints(m)
        sea:SetColorTexture(0.42, 0.47, 0.44, 1)
        for _, c in ipairs({ 1414, 1415 }) do
            local r, l = Plan.Rect(c), D.Land(m, V.lv, c, D.MaskArt(c))
            if l then
                local sc = r.w * 176 / 36800 / l.LW
                l.f:SetScale(sc)
                l.f:SetPoint("TOPLEFT", m, "TOPLEFT", (r.x - 11600) * 176 / 36800 / sc, -(r.y - 1140) * 176 / 36800 / sc)
            end
        end
        V.mini = m
    end
    local k = w / 176
    m:SetScale(k)
    m:ClearAllPoints()
    m:SetPoint("CENTER", V.stage, "TOPLEFT", x / k, -y / k)
    m:SetAlpha(C01(a))
    m:Show()
    V.miniOn = true
end
-- a dungeon's own little picture; one it hasn't got yet wears the emblem the replays give it
local OWN = { [33] = 1, [43] = 1, [47] = 1, [48] = 1, [70] = 1, [109] = 1, [189] = 1, [209] = 1, [229] = 1, [230] = 1, [289] = 1, [329] = 1, [389] = 1, [429] = 1,
    [2959] = 1, [2974] = 1, [2981] = 1, [2994] = 1, [2998] = 1, [2999] = 1, [3001] = 1, [3052] = 1 }
local function Icon(p, dg, x, y, w, h, a, turn)
    dg = ns.FilmPick.Raw(dg)
    if OWN[dg] then return Tex(p, FILM .. dg, x, y, w, h or w, 1, 1, 1, a or 1, 0, 1, 0, 1, turn) end
    local c = H._DungeonArt(dg)
    if c then return Tex(p, c.file, x, y, w * 0.8, (h or w) * 0.8, 1, 1, 1, a or 1, c.x / c.sw, (c.x + c.w) / c.sw, c.y / c.sh, (c.y + c.h) / c.sh) end
    return Tex(p, ART .. "deeds", x, y, w * 0.8, (h or w) * 0.8, 1, 1, 1, a or 1, 0, 1 / 8, 0, 1)
end

---------------------------------------------------------------------------
-- Pieces
---------------------------------------------------------------------------
local function Vign(a) Tex("mul", ART .. "vignette", WW / 2, SH / 2, WW, SH, 0, 0, 0, a) end
local function Side(x, y, w, h, a, a0, a1)
    local q = Take(V.hg)
    if not q.file then q:SetColorTexture(1, 1, 1, 1) q.file = "white" end
    Box(q, V.h, x, y, w, h)
    if q.a0 ~= a * a0 or q.a1 ~= a * a1 then
        q.a0, q.a1 = a * a0, a * a1
        q:SetGradient("HORIZONTAL", CreateColor(0, 0, 0, q.a0), CreateColor(0, 0, 0, q.a1))
    end
end
local function Shade(x, y, w, h, a) -- a dark strip: whole across w, soft beyond it
    if a <= 0.01 then return end
    Side(x - w / 2 - 60, y, 120, h, a, 0, 1)
    Side(x, y, w, h, a, 1, 1)
    Side(x + w / 2 + 60, y, 120, h, a, 1, 0)
end
local function Fits(text, size, wide) return min(size, floor(size * (wide or 900) / max(1, Width(text, size)))) end
local function Card(x, a, s1, y1, z1, s2, y2, z2) -- under one or two lines of words, each text, y, size: always wider and taller than they are
    if a <= 0.01 then return end
    local w, top, bot = Width(s1, z1), y1 - z1 * 0.92 - 12, y1 + z1 * 0.22 + 12
    if s2 then w, top, bot = max(w, Width(s2, z2)), min(top, y2 - z2 * 0.92 - 12), max(bot, y2 + z2 * 0.22 + 12) end
    Shade(x, (top + bot) / 2, w + 30, bot - top, a)
end
-- A crit: jumps out of the spot too big, snaps to size, hangs, then floats up and is gone.
local RIGHT = WW -- where the words must stop: short of the quest log, when it's open
local function Crit(text, x, y, size, color, b, dur, up)
    if b < 0 or b > dur then return end
    local k = b < 0.06 and Mix(0.5, 1.9, b / 0.06) or b < 0.17 and Mix(1.9, 0.93, (b - 0.06) / 0.11) or b < 0.25 and Mix(0.93, 1, (b - 0.17) / 0.08) or 1
    local rise = (up or 44) * Ease((b - 0.3) / max(0.1, dur - 0.3))
    local wide = Width(text, size) / 2 + 14
    Say(text, Clamp(x, wide, RIGHT - wide), max(size * 0.6 + 6, y - rise), size, color, C01(b / 0.03) * Ease((dur - b) / 0.25), k, "c", nil, OUT)
end
local function Pinball(dg, x, y, s, b, n) -- a place's picture, struck: it squashes, rings and shakes its count
    local q = b < 1.2 and exp(-b * 7) * cos(b * 26) or 0
    Glow("mul", x, y + s * 0.42, s * 1.0, 0, 0, 0, 0.5)
    if b < 0.55 then
        Glow("add", x, y, s * 3.2, 1, 0.75, 0.3, 0.9 * (1 - b / 0.55))
        local r = s * (1 + 3.2 * Ease(b / 0.5))
        Tex("top", ART .. "ring", x, y, r, r, 1, 0.85, 0.45, 1 - b / 0.55)
    end
    Icon("over", dg, x, y - s * 0.16 * max(0, q), s * (1 + 0.32 * q), s * (1 - 0.26 * q))
    if n and n > 1 then Crit("\195\151" .. n, x + s * 0.62, y + s * 0.36, 20 + min(8, n), GOLD, min(b, 0.29), 9, 0) end
end
local SKY = { "sun", "moon" }
local dated, datedAs = nil, nil
local function Today(d, t) if dated ~= d then dated, datedAs = d, Day(t) end return datedAs end
local function Arc(p) return WW / 2 - 450 * cos(pi * p), SKYH - 4 - 64 * sin(pi * p) end
local function Sky(a) -- the day, and its date, under a sky that goes round once for each
    if a <= 0.01 then return end
    local t = TimeAt(U)
    local d, h = DayAt(t)
    local night = Ease((h - 15.5) / 3) * Ease((24.6 - h) / 0.8)
    local cx = WW / 2
    local speed = abs(TimeAt(U + 0.02) - TimeAt(U - 0.02)) / 86400 / 0.04 -- days a second
    local blur = Ease((speed - 2.6) / 2.5) -- too quick for the eye: the sun and the moon run together
    night = Mix(night, 0.45, blur)
    local r, g, bb = Mix(0.20, 0.03, night), Mix(0.33, 0.04, night), Mix(0.46, 0.13, night)
    Rect("bg", cx, SKYH / 2, WW, SKYH, r, g, bb, 0.93 * a)
    Rect("mid", cx, SKYH, WW, 2, 0.85, 0.65, 0.3, 0.8 * a)
    for i = 1, 44 do -- its stars
        local x, y = cx + (Rnd(i * 7) - 0.5) * WW, 6 + (SKYH - 16) * Rnd(i * 13)
        Glow("add", x, y, 5 + 6 * Rnd(i * 5), 0.8, 0.88, 1, night * a * (1 - blur) * (0.5 + 0.4 * sin(U * 5 + i)))
        if blur > 0 then Rect("top", x, y, 40 + 130 * Rnd(i * 5), 1.5, 0.8, 0.88, 1, 0.35 * blur * a) end
    end
    if blur > 0 then
        for i = 1, 40 do
            local p = acos(1 - (i - 0.5) / 20) / pi
            local x, y = Arc(p)
            local warm = 0.5 + 0.5 * sin(p * 9 - U * 16)
            Glow("add", x, y, 92, Mix(0.55, 1, warm), Mix(0.65, 0.75, warm), Mix(1, 0.3, warm), 0.30 * blur * a)
        end
    end
    for i, name in ipairs(SKY) do
        local p = i == 1 and h / 16.5 or (h - 15.5) / 8.5
        if p >= 0 and p <= 1 then
            local x, y = Arc(p)
            local f = a * Ease(p / 0.08) * Ease((1 - p) / 0.08) * (1 - blur)
            Glow("add", x, y, i == 1 and 210 or 160, i == 1 and 1 or 0.55, 0.7, i == 1 and 0.25 or 1, 0.5 * f)
            Tex("plate", FILM .. name, x, y, i == 1 and 78 or 68, i == 1 and 78 or 68, 1, 1, 1, f, 0, 1, 0, 1, i == 1 and U * 0.5 or 0)
        end
    end
    local since = 9 -- how long ago in the film this day began
    for i = 1, 14 do if DayAt(TimeAt(U - i / 24)) ~= d then since = (i - 1) / 24 break end end
    Say("DAY " .. d, cx, 66, 42, GOLD, a, 1 + 0.35 * exp(-since * 11) * (1 - blur), "c", nil, OUT)
    Say(Today(d, t), cx, 88, 17, INK, a, 1, "c", nil, OUT)
end
-- The bar at the foot: where you are in their life, and in the film. Its
-- buttons are Film.lua's; LIFE and FILMBAR are where each line lies.
local LIFE, FILMBAR = { 132, 668 }, { 690, 784 }
W.LIFE, W.FILMBAR = LIFE, FILMBAR
local function M(v) return ("%d:%02d"):format(floor(v / 60), floor(v % 60)) end
local function LifeX(q) return Mix(LIFE[1], LIFE[2], C01((q - S.t0) / (S.t1 - S.t0))) end
local function Foot(s)
    local t = TimeAt(U)
    local x0, x1 = LIFE[1], LIFE[2]
    local px = LifeX(t)
    Rect("foot", WW / 2, FOOT, WW, 46, 0.05, 0.035, 0.022, 1)
    Rect("foot2", WW / 2, 622.5, WW, 1.5, 0.6, 0.45, 0.2, 1)
    Say("Day " .. DayAt(t), 46, FOOT + 1, 20, GOLD, 1, 1, "l")
    Say("of " .. S.days, 46, FOOT + 17, 12, DIM, 1, 1, "l")
    Rect("foot2", (x0 + x1) / 2, FOOT, x1 - x0, 14, 0.17, 0.12, 0.07, 1)
    Rect("foot2", (x0 + px) / 2, FOOT, max(1, px - x0), 14, 0.55, 0.12, 0.07, 1)
    local step = 86400 / (S.t1 - S.t0) * (x1 - x0)
    for i = 0, S.days - 1, step < 3 and 7 or 1 do -- one notch a day, a longer one each week
        local x, wk = x0 + i * step, i % 7 == 0
        if x <= x1 then Rect("foot3", x, FOOT + (wk and 0 or 4), 1.2, wk and 14 or 6, 0.8, 0.62, 0.32, 0.55) end
    end
    for _, q in ipairs(S.scenes) do -- the scenes that get a proper look
        local a, b = LifeX(q[1]), LifeX(q[2])
        Rect("foot3", (a + b) / 2, FOOT - 12, max(7, b - a), 4, 1, 0.8, 0.25, q[3] == s and 1 or 0.4)
    end
    Rect("foot4", px, FOOT, 5, 24, 0.08, 0.04, 0.02, 1)
    Rect("foot4", px, FOOT, 2.6, 21, 1, 0.86, 0.3, 1)
    S.from, S.to = S.from or date("%b %d", S.t0), S.to or date("%b %d", S.t1)
    Say(S.from, x0, FOOT + 16, 11, DIM, 1, 1, "l", nil, "")
    Say(S.to, x1, FOOT + 16, 11, DIM, 1, 1, "r", nil, "")
    local f0, f1, g = FILMBAR[1], FILMBAR[2], C01(W.Clock(U) / W.Clock(S.len))
    Rect("foot2", (f0 + f1) / 2, FOOT + 9, f1 - f0, 5, 0.25, 0.2, 0.13, 1)
    Rect("foot3", f0 + (f1 - f0) * g / 2, FOOT + 9, max(1, (f1 - f0) * g), 5, 0.9, 0.85, 0.7, 1)
    Say(M(W.Clock(U)) .. " / " .. M(W.Clock(S.len)), f1, FOOT - 3, 14, INK, 1, 1, "r")
end
W.Foot = Foot
local function Where(z, a) -- the world in the corner, and where on it you are
    local x0, y0, k = 16, 14, 176 / 36800
    Rect("plate", x0 + 88, y0 + 55, 182, 116, 0.6, 0.45, 0.2, a)
    Rect("plate", x0 + 88, y0 + 55, 178, 112, 0.05, 0.035, 0.02, a)
    World(x0 + 88, y0 + 55, 176, a)
    local r = Plan.Rect(z)
    local x, y, q = x0 + (r.x + r.w / 2 - 11600) * k, y0 + (r.y + r.h / 2 - 1140) * k, 30 + 7 * sin(U * 6)
    Glow("h6", x, y, 46, 1, 0.7, 0.2, a)
    Tex("h6", ART .. "ring", x, y, q, q, 1, 0.85, 0.35, a)
    Disc("h4", x, y, 9, 0.1, 0.03, 0.02, a) Disc("h5", x, y, 6, 1, 0.85, 0.3, a)
end
local function Streaks(dx, dy, a, burst) -- speed: lines along the way the camera goes, or out from the middle
    if a <= 0.01 then return end
    local an, f = atan2(dy, dx), floor(U * 24)
    for i = 1, burst and 46 or 34 do
        local r1, r2 = Rnd(i * 7 + f * 13), Rnd(i * 3 + f * 5)
        if burst then
            local w, d = r1 * 6.283, 190 + 380 * r2
            Rect("top", WW / 2 + cos(w) * d, SH / 2 + sin(w) * d * 0.75, 90 + 150 * r2, 2 + 2 * r1, 1, 0.95, 0.8, a * (0.25 + 0.4 * r2), -w)
        else Rect("top", r1 * WW, r2 * SH, 260 + 300 * Rnd(i), 1.5 + 3 * r2, 1, 0.95, 0.82, a * (0.2 + 0.35 * r1), -an) end
    end
end

-- A blow: the sword (or the skull) comes down out of the sky and sticks.
local function Drop(e, held)
    local b = U - e.u
    if b < -0.16 then return end
    local x, y = X(e.px), Y(e.py)
    if x < -200 or x > WW + 200 or y < -300 or y > SH + 300 then return end
    local kill = e.kind == "kill"
    local mark = (e.kind == "quest" or e.kind == "level") and e.kind
    local big = held and 1 or 0.62
    if b < 0 then
        local g = 1 + b / 0.16
        Glow("mul", x, y, 40 + 60 * g, 0, 0, 0, 0.6 * g)
        local yy = y - 520 * (1 - g * g)
        if kill then Tex("over", FILM .. "sword", x, yy - 74, 156, 156) elseif mark then Tex("over", FILM .. mark, x, yy - 50, 128, 128) else Tex("over", SKULL, x, yy - 30, 90, 90) end
        return
    end
    if not mark then Tex("mul", ART .. "splat" .. (floor(e.t) % 3 + 1), x, y, 92 * big, 92 * big, kill and 0.42 or 0.5, 0.02, 0.02, 0.92, 0, 1, 0, 1, Rnd(e.t % 997) * 6) end
    if mark then
        local lvl = mark == "level"
        local s = (lvl and 104 or 128) * big
        Glow("mul", x, y + 3, s * 0.8, 0, 0, 0, 0.6)
        if lvl and b < 1.5 then -- the light that comes down when you gain one
            local f = Ease(b / 0.12) * Ease((1.5 - b) / 0.7)
            for i = -1, 1 do Tex("add", ART .. "beam", x + i * 26, y - 330, 150 - 40 * abs(i), 760, 1, 0.82, 0.35, (0.75 - 0.25 * abs(i)) * f) end
            for i = 1, 20 do
                local q = (b * 0.9 + Rnd(i * 3)) % 1
                Glow("top", x + (Rnd(i * 7) - 0.5) * 130, y - 330 * q, 12, 1, 0.9, 0.5, f * (1 - q))
            end
        end
        Tex("over", FILM .. mark, x, y - s * 0.44 - 12 * abs(sin(min(b, 0.4) / 0.4 * pi)) * (1 - C01(b / 0.4)), s, s * (1 + 0.25 * exp(-b * 12)))
    elseif kill then
        local s = 156 * big * (1 + 0.12 * exp(-b * 9))
        Tex("over", FILM .. "sword", x, y - s * 0.475, s, s, 1, 1, 1, 1, 0, 1, 0, 1, 0.12 * sin(b * 42) * exp(-b * 6) + (Rnd(e.t % 101) - 0.5) * 0.35)
    else
        local s = 70 * big * (1 + 0.4 * exp(-b * 9))
        Tex("over", SKULL, x, y - 12 - 26 * abs(sin(min(b, 0.35) / 0.35 * pi)) * (1 - C01(b / 0.35)), s, s)
    end
    if b < 0.8 then
        local r, g, bb = 1, (kill or mark) and 0.78 or 0.16, (kill or mark) and 0.35 or 0.1
        Glow("top", x, y, 150 + 700 * b, r, g, bb, exp(-b * 8))
        for i = 0, 1 do
            local q = (b - i * 0.07) / 0.6
            if q > 0 and q < 1 then Tex("top", ART .. "ring", x, y, 60 + (520 + 40 * e.run) * Ease(q), 30 + (300 + 20 * e.run) * Ease(q), r, g, bb, 0.95 * (1 - q)) end
        end
        for i = 1, 16 + 3 * e.run do
            local an, rr = Rnd(e.t % 911 + i) * 6.283, (40 + 190 * Rnd(i * 3 + e.t % 31)) * (1 - exp(-b * 7))
            Glow("top", x + cos(an) * rr, y + sin(an) * rr * 0.6 - 90 * b * (1 - b) + 60 * b * b, 10 * (1 - b / 0.8) + 2, 1, (kill or mark) and 0.7 or 0.25, 0.2, 1 - b / 0.8)
        end
        for i = 1, 9 do -- the ground gives
            local an = Rnd(e.t % 77 + i * 5) * 6.283
            Glow("mid", x + cos(an) * (30 + 110 * b), y + sin(an) * (12 + 44 * b), 40 + 90 * b, 0.62, 0.52, 0.36, 0.42 * (1 - b / 0.8))
        end
    end
end
local SIZE = { 36, 46, 56, 66, 78, 92 }
local HEAT = { "#ffffff", "#ffe07a", "#ffc832", "#ffa41e", "#ff7d14", "#ff5a0a" }
local function Shout(e, nxt) -- its words, crit off the pin
    local b, x, y = U - e.u, X(e.px), Y(e.py)
    local last = e == e.shot.last
    local dur = last and 1.9 or (e.over or e.again) and 1.45 or 1.15
    if nxt then dur = min(dur, nxt.u - (nxt.lead or 0.05) - e.u + 0.12) end
    if e.kind == "death" then
        if e.heal then dur = 0.8 end
        Crit("YOU FALL", x, y - 96, e.shot.log and 46 or 64, "#ff4030", b, min(dur, 1.35))
        if (e.broke or 0) > 1 then Crit("STREAK OF " .. e.broke .. " BROKEN", x, y - 40, 30, "#ffb3a8", b - 0.22, min(dur, 1.35) - 0.2) end
        return
    end
    local n = min(6, e.run)
    if e.kind == "quest" or e.kind == "level" then
        local lvl = e.kind == "level"
        Crit(e.words, x, y - 128, lvl and 74 or 34 + 4 * n, lvl and "#ffe07a" or "#ffd824", b - 0.02, dur)
        if e.say and not e.shot.log then Crit(e.say, x, y + 40, 25, INK, b - 0.1, dur - 0.05, -8) end
        return
    end
    if e.words ~= "" then Crit(e.words, x, y - 150 - n * 4, SIZE[n], HEAT[n], b - 0.02, dur, e.over and 0) end
    if e.over then -- stands still over the count, to be read
        local size = 44
        local wide = Width(e.over, size) / 2 + 14
        Say(e.over, Clamp(x, wide, RIGHT - wide), max(size + 6, y - 162 - n * 4 - SIZE[n]), size, "#ffffff", Ease((b - 0.1) / 0.12) * Ease((dur - b) / 0.25), 1, "c", nil, OUT)
    end
    if e.n then
        local r, g, bb = ClassRGB(e.c)
        Crit(e.again and e.n .. ", again" or e.n, x, y + 44, e.again and 32 or 26, HexOf(r, g, bb), b - 0.08, e.shot.kind == "montage" and dur or min(dur, 1.0), -10)
    end
end

local Draw, Pins = {}, nil
W.Draw = Draw
---------------------------------------------------------------------------
-- The shots
---------------------------------------------------------------------------
-- where each land lies on its map: left, right, top, bottom
local SHAPE = {[1411] = { 0.377, 0.590, 0.085, 0.783 }, [1412] = { 0.318, 0.670, 0.091, 0.938 }, [1413] = { 0.375, 0.645, 0.053, 0.924 }, [1416] = { 0.105, 0.838, 0.109, 0.880 }, [1417] = { 0.162, 0.934, 0.158, 0.880 }, [1418] = { 0.006, 0.908, 0.120, 0.897 }, [1419] = { 0.295, 0.752, 0.073, 0.821 }, [1420] = { 0.078, 0.971, 0.211, 0.812 }, [1421] = { 0.357, 0.703, 0.050, 0.912 }, [1422] = { 0.332, 0.684, 0.065, 0.897 }, [1423] = { 0.070, 0.941, 0.138, 1.000 }, [1424] = { 0.113, 0.926, 0.100, 0.804 }, [1425] = { 0.070, 0.805, 0.085, 0.903 }, [1426] = { 0.084, 0.857, 0.164, 0.959 }, [1427] = { 0.025, 0.820, 0.050, 0.853 }, [1428] = { 0.086, 1.000, 0.226, 0.792 }, [1429] = { 0.162, 0.908, 0.123, 0.906 }, [1430] = { 0.316, 0.633, 0.199, 0.924 }, [1431] = { 0.096, 0.961, 0.138, 0.868 }, [1432] = { 0.168, 0.859, 0.088, 0.924 }, [1433] = { 0.092, 0.908, 0.106, 0.956 }, [1434] = { 0.221, 0.697, 0.038, 0.721 }, [1435] = { 0.043, 0.928, 0.062, 0.935 }, [1436] = { 0.287, 0.705, 0.117, 0.906 }, [1437] = { 0.172, 0.990, 0.161, 0.886 }, [1438] = { 0.230, 0.730, 0.220, 0.859 }, [1439] = { 0.346, 0.742, 0.032, 0.974 }, [1440] = { 0.105, 0.994, 0.173, 0.868 }, [1441] = { 0.105, 0.936, 0.155, 0.988 }, [1442] = { 0.189, 0.850, 0.032, 0.979 }, [1443] = { 0.264, 0.824, 0.047, 0.971 }, [1444] = { 0.262, 0.881, 0.056, 0.912 }, [1445] = { 0.322, 0.723, 0.132, 0.903 }, [1446] = { 0.254, 0.697, 0.056, 0.874 }, [1447] = { 0.113, 0.898, 0.103, 0.918 }, [1448] = { 0.330, 0.670, 0.032, 0.971 }, [1449] = { 0.215, 0.816, 0.079, 0.953 }, [1450] = { 0.234, 0.830, 0.170, 0.874 }, [1451] = { 0.125, 0.695, 0.085, 0.874 }, [1452] = { 0.283, 0.715, 0.044, 0.935 }, [2482] = { 0.096, 0.932, 0.161, 0.883 }, [2548] = { 0.324, 0.867, 0.150, 0.865 }, [2652] = { 0.371, 0.824, 0.399, 0.894 }}
local function Lift(z, up, alpha, flash, tall) -- a land raised off the map: its shadow, its thickness, and the land itself
    local r, q = Plan.Rect(z), SHAPE[z]
    if not q or up <= 0 then return end
    local w, h = r.w * (X(1) - X(0)), r.h * (Y(1) - Y(0))
    local x, y = X(r.x + r.w / 2), Y(r.y + r.h / 2)
    local cx, cy = x + ((q[1] + q[2]) / 2 - 0.5) * w, y + ((q[3] + q[4]) / 2 - 0.5) * h
    local s = 1 + (tall and Clamp(210 / ((q[2] - q[1]) * w) - 1, 0.3, 1.3) or 0.3) * up
    local px, py = cx + (x - cx) * s, cy + (y - cy) * s
    local high = Clamp((q[4] - q[3]) * h * 0.22, 9, 34) * up
    local f, soft = LAND .. z, D.MaskArt(z)
    Tex("h0", soft, px + high * 0.3, py + high * 0.55, w * s * 1.02, h * s * 1.02, 0, 0, 0, 0.7 * alpha * up)
    Tex("h0", f, x, y, w, h, 0.03, 0.02, 0.01, 0.6 * alpha * up)
    Tex("h0", soft, px, py - high, w * s * 1.07, h * s * 1.09, 1, 0.82, 0.35, (0.55 + 0.25 * sin(U * 7)) * alpha * up)
    local thick = max(2, floor(high * 0.36))
    for i = thick, 1, -1 do local m = 0.55 - 0.4 * i / thick Tex("h1", f, px, py - high + i * 1.5, w * s, h * s, m, m * 0.66, m * 0.36, alpha) end
    LandAt(z, px, py - high, w * s, h * s, alpha)
    if flash > 0 then Tex("h6", f, px, py - high, w * s, h * s, 1, 0.85, 0.5, 0.6 * flash * alpha) end
    return cx, cy - high, (q[2] - q[1]) * w * s, (q[4] - q[3]) * h * s
end
function Draw.open(s, a)
    local out = Ease((s.len + 0.15 - a) / 0.4)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.015, 0.02, Mix(0.35, 0.72, Ease(a / 0.5)) * out)
    Vign(0.6)
    local g = Ease((a - 0.4) / 0.3) * out
    local r1, g1, b1 = ClassRGB(S.class)
    if g > 0 then
        Glow("add", WW / 2, 214, 420, r1, g1, b1, 0.5 * g)
        ClassIcon(S.class, WW / 2, 214, 110 * (1 + 0.6 * exp(-max(0, a - 0.4) * 9)), g)
    end
    Slam(S.who:upper(), WW / 2, 372, 92, HexOf(r1, g1, b1), a - 0.55, s.len - 0.5, nil, OUT)
    Slam((s.lv and "Level " .. s.lv .. " " or "") .. S.class:lower(), WW / 2, 416, 30, INK, a - 0.95, s.len - 0.9, nil, OUT)
    Slam(S.days .. " days", WW / 2, 482, 44, GOLD, a - 1.35, s.len - 1.3, nil, OUT)
    Slam(Day(S.t0) .. " to " .. Day(S.t1), WW / 2, 518, 24, INK, a - 1.6, s.len - 1.55, nil, OUT)
end
function Draw.stage(s, a)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.02, 0.04, 0.55 * Ease((a - 0.3) / 0.4) * Ease((s.len - a) / 0.3))
    Vign(0.45)
    if a < HOLD + 0.1 then Pins(nil, true) end
    Sky(Ease((HOLD - 0.05 - a) / 0.2))
    local dive = C01((a - HOLD) / (s.len - HOLD))
    local low, hx, hy, hw
    for n, z in ipairs(s.many or { s.z }) do
        local r, q = Plan.Rect(z), SHAPE[z]
        local k = X(1) - X(0)
        local x, y, w = X(r.x + r.w / 2), Y(r.y + r.h / 2), r.w * k
        if q then x, y, w = X(r.x + r.w * (q[1] + q[2]) / 2), Y(r.y + r.h * (q[3] + q[4]) / 2), max((q[2] - q[1]) * r.w, (q[4] - q[3]) * r.h) * k end
        if y > 370 then low = true end
        local b = a - 0.7 - (n - 1) * 0.3
        local on = Ease((HOLD + 0.15 - a) / 0.2)
        if s.many then
            if n == 1 then
                local x0, x1, y0, y1 = 1e9, -1e9, 1e9, -1e9
                for _, o in ipairs(s.many) do
                    local v, t = Plan.Rect(o), SHAPE[o]
                    if t then x0, x1, y0, y1 = min(x0, X(v.x + v.w * t[1])), max(x1, X(v.x + v.w * t[2])), min(y0, Y(v.y + v.h * t[3])), max(y1, Y(v.y + v.h * t[4])) end
                end
                hx, hy, hw = (x0 + x1) / 2, (y0 + y1) / 2 - 8, max(x1 - x0, y1 - y0) * 1.28
            end
            x, y, w = hx, hy, hw / 1.28
        end
        if n == 1 then for i = 0, 1 do -- the halo closes in on it
            local g = (b + 0.55 - i * 0.2) / 0.6
            if g > 0 and g < 1 then local m = max(110, w) * (3.4 - 2 * g) Tex("top", ART .. "ring", x, y, m, m, 1, 0.8, 0.3, 0.9 * g) end
        end end
        if b > 0 then -- the land comes up through it with a jolt, and hangs there
            local up = (b < 0.35 and 1.18 * Ease(b / 0.35) or 1 + 0.18 * exp(-(b - 0.35) * 7) * cos((b - 0.35) * 16)) + 0.04 * sin(b * 3)
            local cx, cy, lw, lh = Lift(z, up * (1 - Ease(dive / 0.7)), Ease((0.85 - dive) / 0.4), exp(-b * 5), not s.many)
            if cx and n == 1 then
                local m = max(lw, lh) * 1.42
                if s.many then cx, cy, m = hx, hy, hw * 1.25 end
                Glow("h0", cx, cy, m * 1.5, 1, 0.68, 0.2, 0.30 * on * Ease(b / 0.4))
                Tex("top", ART .. "ring", cx, cy, m * (1 + 0.02 * sin(U * 6)), m * (1 + 0.02 * sin(U * 6)), 1, 0.84, 0.36, 0.95 * on * Ease(b / 0.3)) -- and stays round it
                for i = 0, 1 do -- beating outwards
                    local g = ((b - 0.3) / (2 * W.BEAT) + i * 0.5) % 1
                    if b > 0.3 then Tex("top", ART .. "ring", cx, cy, m * (1 + 0.75 * g), m * (1 + 0.75 * g), 1, 0.78, 0.3, 0.55 * (1 - g) * on) end
                end
            end
            if b < 0.8 then
                for i = 1, 26 do
                    local an = Rnd(i * 5) * 6.283
                    local rr = w * (0.42 + 0.5 * b * Rnd(i * 3))
                    Glow("h6", x + cos(an) * rr, y + sin(an) * rr * 0.6 + 14, 26 * (1 - b / 0.8), 0.7, 0.55, 0.3, 0.6 * (1 - b / 0.8))
                end
            end
        end
    end
    local ty = low and 190 or 510 -- the words keep clear of the land
    local out = HOLD + 0.05
    if a > 0.95 and a < out then Card(WW / 2, 0.78 * Ease((a - 0.95) / 0.15) * Ease((out - a) / 0.15), s.name, ty, 58, s.sub, ty + 48, 24) end
    Slam(s.name, WW / 2, ty, 58, GOLD, a - 1.0, out - 1.0, nil, OUT)
    Slam(s.sub, WW / 2, ty + 48, 24, INK, a - 1.3, out - 1.3, nil, OUT)
    if a > HOLD then Streaks(1, 0, sin(pi * dive), true) end
    if a < 0.7 then W.DrawPops(U) end
end
-- The Spirit Healer's visit; her line comes with the plan
local function Healer(e)
    local b, T = U - e.u, e.healT
    if not e.heal or b < e.go - 0.1 or b > T + 0.5 then return end
    local cold = Ease((b - e.go + 0.1) / 0.35) * Ease((T + 0.1 - b) / 0.55)
    Rect("h1", WW / 2, SH / 2, WW, SH, 0.05, 0.10, 0.20, 0.62 * cold)
    local x0, y0, gx, gy = X(e.px), Y(e.py), X(e.gx), Y(e.gy)
    local go, fly = e.go, min(e.fly, T * 0.3)
    local g = Ease((b - go) / fly)
    Tex("h2", SKULL, x0, y0 - 12, 62, 62, 0.6, 0.75, 1, 0.55 * cold)
    local arc = min(90, 40 + abs(gx - x0) * 0.15)
    local function Way(m) return Mix(x0, gx, m), Mix(y0, gy, m) - arc * sin(pi * m) end
    if b < T - 0.35 then -- your soul
        for i = 0, 9 do local m = g - i * 0.045 if m > 0 and (g < 1 or i == 0) then local x, y = Way(m) Glow("h6", x, y, 74 - 6 * i, 0.55, 0.82, 1, (0.9 - 0.08 * i) * cold) end end
    end
    -- she stands beside the graveyard, on the side with room
    local side = gx + 230 > RIGHT and -1 or 1
    local hx, hy = Clamp(gx + side * 118, 150, RIGHT - 150), Clamp(gy - 40, 220, SH - 130)
    local al = Ease((b - go - fly * 0.6) / 0.25) * Ease((T + 0.4 - b) / 0.4)
    if al > 0 then
        Glow("h3", hx, hy, 300, 0.55, 0.75, 1, 0.45 * al)
        Tex("h4", ART .. "healer", hx, hy + 3 * sin(U * 3), 252, 126, 1, 1, 1, al)
        Say("Spirit Healer", hx, hy - 66, 19, "#1eff00", al, 1, "c", nil, OUT)
        local s = e.line
        local t = al * Ease((b - go - fly) / 0.12)
        if s and t > 0 then
            local w = Width(s, 26) * 1.06 + 44
            local bx, by = Clamp(hx, w / 2 + 12, RIGHT - w / 2 - 12), hy - 116
            local k = 1 + 0.12 * exp(-(b - go - fly) * 12)
            Rect("h4", bx, by, (w + 4) * k, 52 * k, 0.75, 0.72, 0.6, t)
            Rect("h5", bx, by, w * k, 48 * k, 0.04, 0.04, 0.05, t)
            Tex("h5", ART .. "arrow", 0, 0, 0.1, 0.1, 0, 0, 0, 0)
            Say(s, bx, by + 9, 26, "#ffffff", t, k, "c")
        end
    end
    local r = b - (T - 0.45) -- and up you get
    if r > 0 then
        local f = Ease(r / 0.08) * Ease((0.9 - r) / 0.6)
        for i = -1, 1 do Tex("h6", ART .. "beam", gx + i * 20, gy - 260, 120 - 30 * abs(i), 620, 1, 0.93, 0.7, (0.8 - 0.25 * abs(i)) * f) end
        Glow("h6", gx, gy, 220, 1, 0.9, 0.6, 0.7 * f)
        local m = 1100 * Ease(r / 0.7)
        Tex("h6", ART .. "ring", gx, gy, m, m * 0.7, 1, 0.9, 0.6, 0.55 * C01(1 - r / 0.7))
    end
end
local function Fight(s)
    Vign(0.4)
    local cur = StopAt(s, U)
    local wide = s.wide and U > s.wide
    for i, e in ipairs(s.list) do
        local b, p, n = U - e.u, s.list[i - 1], s.list[i + 1]
        Drop(e, e == cur and not wide)
        if b >= 0 and b < 2 and not wide then Shout(e, n) end
        if e.heal and not wide then Healer(e) end
        if b >= 0 and b < 0.07 then
            local red = e.kind == "death"
            Rect("top", WW / 2, SH / 2, WW, SH, 1, red and 0.2 or 0.9, red and 0.15 or 0.7, (e.kind == "quest" and 0.14 or s.kind == "montage" and 0.16 or 0.32) * (1 - b / 0.07))
        end
        if e.mode and p and b < 0 and b > -e.lead then
            local g = C01((b + e.lead) / (e.lead * 0.82))
            if e.mode == "through" then
                Streaks(1, 0, 1.2 * sin(pi * g), true)
                if abs(g - 0.5) < 0.1 then Rect("top", WW / 2, SH / 2, WW, SH, 1, 0.95, 0.85, 0.85 * (1 - abs(g - 0.5) / 0.1)) end
            elseif g < 1 then Streaks(e.px - p.px, e.py - p.py, 1.3 * sin(pi * g)) end
        end
    end
    return cur
end
local function QuestLog(s, a)
    if not s.rows then
        s.rows = {}
        for _, e in ipairs(s.list) do
            if e.kind == "quest" then for i, n in ipairs(e.names) do
                    local at, was = e.u + 0.1 + 0.13 * (i - 1)
                    for _, r in ipairs(s.rows) do if r[1] == n and not r[3] then was = r end end
                    if was then was.more = was.more or {} was.more[#was.more + 1] = at else s.rows[#s.rows + 1] = { n, at } end
                end
            elseif e.kind == "level" then s.rows[#s.rows + 1] = { e.words, e.u + 0.1, true } end
        end
        while #s.rows > 12 do table.remove(s.rows, 1) end -- the later ones, if there are too many
    end
    local f = Ease(a / 0.35) * Ease((s.u0 + s.len - U) / 0.3)
    local w, n = 330, #s.rows
    local h = 74 + n * 33
    local x, y0 = WW - 20 - w / 2 + 380 * (1 - f), 306 - h / 2
    Rect("h0", x + 5, y0 + h / 2 + 7, w + 10, h + 10, 0, 0, 0, 0.5)
    for i, r in ipairs({ { 5, 0.09, 0.05, 0.02 }, { 3.5, 0.72, 0.55, 0.25 }, { 1.5, 0.2, 0.12, 0.05 } }) do Rect("h" .. i, x, y0 + h / 2, w + 2 * r[1], h + 2 * r[1], r[2], r[3], r[4], 1) end
    Tex("h4", ART .. "floor-page", x, y0 + h / 2, w, h, 0.95, 0.88, 0.74, 1, 0.15, 0.85, 0.2, 0.2 + 0.6 * min(1, h / w))
    Say("Quests", x, y0 + 40, 30, "#3a1c08", 1, 1, "c", nil, "")
    Rect("h5", x, y0 + 52, w - 50, 1.5, 0.35, 0.2, 0.08, 0.6)
    for i, q in ipairs(s.rows) do
        local b, y = U - q[2], y0 + 82 + (i - 1) * 33
        if b > 0 then
            local n = 1 -- the same name again: a chain, counted on its own line
            for _, m in ipairs(q.more or {}) do if U >= m then n, b = n + 1, U - m end end
            local text = n > 1 and q[1] .. "  \195\151" .. n or q[1]
            local k = n > 1 and 1 or Ease(b / 0.12)
            local size = floor(min(19, 19 * (w - 74) / Width(text, 19)))
            Tex("h7", FILM .. (q[3] and "level" or "quest"), x - w / 2 + 25, y - 7, 34 * (1 + 1.4 * exp(-b * 10)), 34 * (1 + 1.4 * exp(-b * 10)), 1, 1, 1, k)
            Say(text, x - w / 2 + 46 + 18 * (n > 1 and 0 or 1 - k), y, size, q[3] and "#8a4a00" or "#2c1608", k, 1, "l", nil, "")
            Glow("h6", x, y - 6, 300, 1, 0.75, 0.3, 0.45 * (1 - b / 0.4))
        end
    end
end
function Draw.zone(s, a)
    RIGHT = s.log and WW - 360 or WW
    Fight(s)
    RIGHT = WW
    if s.log then QuestLog(s, a) end
    Where(s.z, Ease(a / 0.2))
    if a < 1.0 and not s.log then
        Card(WW / 2, 0.7 * Ease((0.95 - a) / 0.2), s.name, 60, 40)
        Slam(s.name, WW / 2, 60, 40, GOLD, a, 1.0, nil, OUT)
    end
    local b = U - s.wide
    if b > 0 then
        local cx = s.log and 316 or WW / 2
        local size = Fits(s.big, 72, s.log and 520 or 900)
        Card(cx, 0.78 * Ease((b - 0.25) / 0.1), s.big, 520, size, s.small, 568, 26)
        Slam(s.big, cx, 520, size, GOLD, b - 0.28, s.len, nil, OUT)
        Slam(s.small, cx, 568, 26, INK, b - 0.5, s.len, nil, OUT)
    end
end
function Draw.montage(s, a)
    Fight(s)
    local z, at = s.z, s.u0
    for _, e in ipairs(s.list) do if e.fresh and U >= e.u - e.lead * 0.59 then z, at = e.z, e.u - e.lead * 0.59 end end
    Where(z, 1)
    local g = 1 - (1 - C01((U - at) / 0.16)) ^ 3 -- the place, hard up against the edge, in on the cut
    local name = Zone(z):upper()
    local w = Width(name, 46) * 1.12 + 60
    local y, off = SH - 50, (1 - g) * (w + 20)
    Rect("mid", w / 2 - off, y, w, 72, 0.06, 0.03, 0.02, 0.88)
    Rect("plate", w - off, y, 5, 72, 1, 0.8, 0.2, 1)
    Say(name, 26 - off, y + 17, 46, GOLD, 1, 1, "l", nil, OUT)
end

-- The painting of a place, out of its door: a first visit.
local BOX = { { 760, 468 }, { 470, 290 } }
local RIM = { { 11, 0.086, 0.051, 0.024 }, { 8.5, 0.478, 0.353, 0.157 }, { 5.5, 0.851, 0.678, 0.333 }, { 2.5, 0.478, 0.353, 0.157 } }
local function Painting(e, b, big)
    local L, place = e.paint, Places.BY[ns.FilmPick.Raw(e.dg)]
    local bw, bh = unpack(BOX[big and 1 or 2])
    local g = (1 - (1 - C01(b / 0.28)) ^ 3) * (1 - Ease((b - L + 0.3) / 0.3))
    local x, y = X(e.px), Y(e.py)
    local tx, ty = big and WW / 2 or Clamp(x, bw / 2 + 24, WW - bw / 2 - 24), big and 262 or Clamp(y, 118 + bh / 2, SH - bh / 2 - 24)
    local px, py, w, h = Mix(x, tx, g), Mix(y, ty, g), max(4, bw * g), max(4, bh * g)
    for i, r in ipairs(RIM) do Rect("h" .. i, px, py, w + 2 * r[1], h + 2 * r[1], r[2], r[3], r[4], 1) end
    if not place then -- the client has no painting of it: its own picture, on parchment
        Tex("h5", ART .. "floor-page", px, py, w, h, 0.46, 0.36, 0.25, 1, 0.15, 0.85, 0.25, 0.75)
        Glow("h6", px, py - 12 * g, 300 * g, 1, 0.55, 0.15, 0.3 * g)
        Icon("h7", e.dg, px, py - 12 * g, max(4, 132 * g * (1 + 0.04 * b)))
    else
    local sc = place.scene
    local near = 1.03 + 0.09 * b
    local cu, cv = (sc.l + sc.r) / 2, (sc.t + sc.b) / 2
    local hu = (sc.r - sc.l) / 2 / near
    local hv = min(hu * bh / bw, (sc.b - sc.t) / 2 / near)
    local fw, fh = sc.w or 512, sc.h or 512
    Tex("h5", Places.Painting(place), px, py, w, h, 1, 1, 1, 1, (cu - hu) / fw, (cu + hu) / fw, (cv - hv) / fh, (cv + hv) / fh)
    for i = 1, #sc.fires, 3 do
        local fx, fy = px + (sc.fires[i] - cu) / hu * w / 2, py + (sc.fires[i + 1] - cv) / hv * h / 2
        if abs(fx - px) < w / 2 - 14 and abs(fy - py) < h / 2 - 14 then
            local fl = 0.5 + sc.flicker * (0.25 * sin(U * 7.3 + i) + 0.2 * sin(U * 17 + i * 2))
            Glow("h6", fx, fy, min(sc.fires[i + 2], 120) * bw / 420 * g, sc.light[1], sc.light[2], sc.light[3], 0.55 * fl * g)
        end
    end
    end
    local c = b - 0.24
    if c > 0 and b < L - 0.25 then
        local name, size = DgName(e.dg):upper(), big and 60 or 34
        size = min(size, floor(size * bw * 0.84 / Width(name, size)))
        local up = ty - bh / 2
        Slam(name, tx, up + (big and 68 or 44), size, GOLD, c, L - 0.5, nil, OUT)
        if big then
            Crit(Plural(e.bosses, "boss"):upper(), tx - 170, ty + 40, 58, "#ffc832", c - 0.45, 1.5, 40)
            Crit(Comma(e.mobs) .. " MONSTERS", tx + 130, ty + 112, 40, "#ffffff", c - 0.8, 1.2, 40)
            if (e.deaths or 0) > 0 then Crit(e.deaths == 1 and "DIED ONCE" or "DIED " .. e.deaths .. " TIMES", tx, ty + 186, 40, "#ff4030", c - 1.1, 0.9, 36) end
        else
            if (e.of or 1) > 1 then Crit("BEST RUN", tx, ty + bh / 2 - 16, 24, INK, c - 0.15, 1.5, 0) end
            Crit(Plural(e.bosses, "boss"):upper(), tx, ty + (place and 62 or 80), 40, "#ffc832", c - 0.35, 1.3, 24)
        end
    end
end
local function Newer(e) -- one line of words at a spot: the newest
    for _, o in ipairs(S.pins) do
        if o.u > e.u and o.u <= U and not o.quiet and o.px and o.kind ~= "run" and o.kind ~= "land" and abs(X(o.px) - X(e.px)) < 150 and abs(Y(o.py) - Y(e.py)) < 60 then return true end
    end
end
function Pins(from, mute) -- what the big map holds by now; returns the painting that's open
    local dg, order, show = {}, {}, nil
    for _, e in ipairs(S.pins) do
        local b = U - e.u
        if b >= 0 and e.kind == "run" then
            if e.paint and b < e.paint and e.open then show = e end
            if not dg[e.dg] then dg[e.dg] = {} order[#order + 1] = e.dg end
            dg[e.dg].nth, dg[e.dg].b = e.count, e.paint and e.open and b - e.paint + 0.12 or b
        end
    end
    table.sort(order)
    for _, k in ipairs(order) do
        local p = dg[k]
        local px, py = At(k)
        if p.b >= 0 and from ~= k then Pinball(k, X(px), Y(py), 46 + min(16, 2 * p.nth), p.b, not mute and not show and p.nth or nil) end
    end
    for _, e in ipairs(S.pins) do
        local b = U - e.u
        if b >= 0 and e.px and e.kind ~= "run" and e.kind ~= "land" then
            local x, y, kill, n = X(e.px), Y(e.py), e.kind == "kill", e.many or 1
            local f = 0.55 + 0.45 * exp(-b * 0.8)
            if e.quiet then f = 0.95 end
            local s = (kill and 58 or 36) * (e.quiet and 1.25 or 1) * (1 + 0.9 * exp(-b * 9))
            if kill or e.quiet or b < 1.4 then
                if not kill and not e.quiet then f = f * Ease((1.4 - b) / 0.4) end
                Tex("face", FILM .. (kill and "sword" or e.kind), x, y - s * 0.475, s, s, 1, 1, 1, f)
            end
            Glow("top", x, y, 130, 1, 0.7, 0.25, 1 - b / 0.4)
            if e.quiet then if not mute and not show and n > 1 then Say("×" .. n, x + 18, y + 4, 19, GOLD, 1, 1, "l", nil, OUT) end
            elseif not mute and b < 1.15 and not Newer(e) then
                local words = kill and n .. " SLAIN" or e.kind == "level" and (e.lvl and "LEVEL " .. e.lvl or "LEVEL UP") or n == 1 and "QUEST DONE" or n .. " QUESTS"
                Crit(words, x, max(y - 52, 148), (e.kind == "level" and 40 or kill and 28 or 22) + 3 * min(4, n), GOLD, b, 1.15, 30)
            end
        end
    end
    return show
end
local function Path(s) -- from place to place, at a pace the eye can follow
    local A
    for _, e in ipairs(s.ev) do
        if A and (abs(A.px - e.px) + abs(A.py - e.py)) > 900 then
            local u1 = e.u
            local u0 = max(A.u + (A.paint or 0) + 0.12, u1 - 1.0)
            if U > u0 and U < u1 + 1.2 then
                local g = Ease((U - u0) / max(0.15, u1 - u0))
                local x1, y1, x2, y2 = X(A.px), Y(A.py), X(e.px), Y(e.py)
                local len = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2)
                local n = floor(len / 11)
                local al = 0.85 * (1 - C01((U - u1) / 1.2))
                for j = 1, n do
                    local m = j / (n + 1)
                    if m <= g then Disc("mul", Mix(x1, x2, m), Mix(y1, y2, m) - sin(pi * m) * len * 0.13, 4, 1, 0.82, 0.44, al) end
                end
                if g > 0 and g < 1 and len > 50 then
                    local px, py, back = Mix(x1, x2, g), Mix(y1, y2, g) - sin(pi * g) * len * 0.13, x2 < x1
                    if (A.px < 25000) ~= (e.px < 25000) then Tex("over", ART .. "zeppelin", px, py - 8, 64, 64, 1, 1, 1, 1, back and 1 or 0, back and 0 or 1)
                    else Tex("over", ART .. "wings", px, py - 4, 48, 48 * (0.75 + 0.25 * sin(U * 14)), 1, 1, 1, 1, 0, 1, 0, 1, -atan2((y2 - y1) - cos(pi * g) * pi * len * 0.13, x2 - x1)) end
                end
            end
        end
        A = e
    end
end
function Draw.lapse(s, a)
    Vign(0.45)
    Path(s)
    local show = Pins()
    if show then Painting(show, U - show.u) end
    local p = select(2, ShotAt(U))
    local after = p and (p.kind == "zone" or p.kind == "montage")
    Sky(after and Ease((a - 0.4) / 0.4) or 1)
    if not show then W.DrawPops(U) end
end

-- A day of dungeons: each painting out of its door, one on the heels of the next.
function Draw.crawl(s, a)
    local up = Ease(a / 0.4) * Ease((s.len - a) / 0.35)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.015, 0.02, 0.66 * up)
    Vign(0.5)
    Pins(nil, true)
    local n, list = 0, s.list
    for _, e in ipairs(list) do if U >= e.u then n = n + 1 end end
    if n == 0 then
        Sky(1)
        local t1, t2 = "ONE DAY", Num(#list) .. " dungeons"
        Card(WW / 2, 0.78 * up, t1, 340, 84, t2, 396, 36)
        Slam(t1, WW / 2, 340, 84, GOLD, a - 0.2, 1.75, nil, OUT)
        Slam(t2, WW / 2, 396, 36, INK, a - 0.8, 1.15, nil, OUT)
    end
    local step = min(130, 760 / #list)
    for i, e in ipairs(list) do -- what's done stands in a row below
        local b = U - e.u
        if b >= 0 and b < e.paint then Painting(e, b, true) end
        local x, y = WW / 2 + (i - (#list + 1) / 2) * step, 566
        Disc("plate", x, y, 72, 0.09, 0.06, 0.03, 0.85 * up)
        Tex("icon", ART .. "ring", x, y, 82, 82, 0.8, 0.6, 0.3, 0.8 * up)
        if b >= 0.3 then
            local q = b - 0.3
            Icon("over", e.dg, x, y, 58 * (1 + 0.9 * exp(-q * 9)), nil, up)
            Glow("add", x, y, 170, 1, 0.75, 0.3, (1 - q / 0.6) * up)
        end
    end
    local c = U - s.done
    if c > 0 then
        local last = s.u0 + s.len - 0.25 - s.done
        local t1, t2 = Num(#list):upper() .. " DUNGEONS IN ONE DAY", Plural(#s.c.all, "run") .. ", " .. Plural(s.bosses, "boss") .. ", " .. Comma(s.mobs) .. " monsters dead"
        local size = Fits(t1, 66)
        Card(WW / 2, 0.78 * up * Ease(c / 0.1), t1, 340, size, t2, 392, 28)
        Slam(t1, WW / 2, 340, size, GOLD, c, last, nil, OUT)
        Slam(t2, WW / 2, 392, 28, INK, c - 0.3, last - 0.3, nil, OUT)
    end
end

-- The grind: the place gets up off the map and becomes a pinball bumper.
function Draw.grind(s, a)
    local up = Ease(a / 0.7) * Ease((s.len - a) / 0.45)
    Vign(0.45)
    Pins(s.dg, up > 0.4)
    Rect("h0", WW / 2, SKYH + (SH - SKYH) / 2, WW, SH - SKYH, 0.03, 0.02, 0.02, 0.6 * up)
    Sky(1)
    local px, py = At(s.dg)
    local hx, hy = X(px), Y(py)
    local cx, cy = Mix(hx, 540, up), Mix(hy, 366, up)
    local n, last, nxt = 0, nil, nil
    for _, e in ipairs(s.list) do if U >= e.u then n, last = n + 1, e elseif not nxt then nxt = e end end
    local b = last and U - last.u or 9
    local size = Mix(48, 146 + 5 * n, up)
    for i = 1, 12 do -- where it came from
        local m = i / 13
        Disc("h1", Mix(hx, cx, m), Mix(hy, cy + size * 0.3, m), 3 + 5 * m, 1, 0.8, 0.4, 0.5 * up)
    end
    local q = b < 1.2 and exp(-b * 7) * cos(b * 26) or 0
    for i = 1, 8 do Tex("h6", ART .. "beam", cx, cy, 50, 660, 1, 0.5, 0.15, (0.04 + 0.012 * n + 0.2 * exp(-b * 5)) * up, 0, 1, 0, 1, i / 8 * pi + U * 0.3) end
    for i = 1, #s.list do -- the lamps round it: one lit for each run
        local an = -pi / 2 + (i - 1) / #s.list * 2 * pi
        local x, y, on = cx + cos(an) * size * 0.78, cy + sin(an) * size * 0.78, i <= n
        if on then Glow("h6", x, y, 46 + (i == n and 110 * exp(-b * 5) or 0), 1, 0.6, 0.15, 0.9 * up) end
        Disc("h2", x, y, 21, 0.09, 0.05, 0.02, up)
        Disc("h3", x, y, 15, on and 1 or 0.3, on and 0.82 or 0.22, on and 0.3 or 0.14, up)
    end
    if b < 0.6 then
        Glow("h6", cx, cy, size * 3.4, 1, 0.6, 0.2, 0.32 * (1 - b / 0.6) * up)
        for i = 0, 1 do local r = size * (0.8 + 2.6 * Ease((b - i * 0.08) / 0.55)) Tex("h6", ART .. "ring", cx, cy, r, r, 1, 0.85, 0.45, (1 - b / 0.6) * up) end
        for i = 1, 22 do
            local an, r = Rnd(i + n * 5) * 6.283, size * 0.4 + 330 * Rnd(i * 3 + n) * (1 - exp(-b * 6))
            Glow("h6", cx + cos(an) * r, cy + sin(an) * r + 120 * b * b, 12 * (1 - b / 0.6) + 2, 1, 0.65, 0.2, 1 - b / 0.6)
        end
    end
    Icon("h4", s.dg, cx + 7 * sin(b * 60) * exp(-b * 8), cy, size * (1 + 0.24 * q), size * (1 - 0.2 * q))
    -- you: the ball, off the bumper, down to a flipper, and back up
    local fy = 572
    if up > 0.5 and nxt then
        local side = n % 2 == 0 and -1 or 1
        local u0, u1 = last and last.u or s.u0 + 0.5, nxt.u
        local g = C01((U - u0) / (u1 - u0))
        local rx, ry, lx = cx + side * size * 0.38, cy + size * 0.42, cx + side * 118
        local bx, by
        if g < 0.5 then
            local m = g * 2
            if last then bx, by = Mix(cx - side * size * 0.38, lx, m) - side * 60 * sin(pi * m), Mix(ry, fy - 18, m * m) - 40 * sin(pi * m)
            else bx, by = Mix(hx, lx, m), Mix(hy, fy - 18, m * m) end
        else local m = g * 2 - 1 bx, by = Mix(lx, rx, m), Mix(fy - 18, ry, 1 - (1 - m) ^ 2) end
        for i = 1, 3 do Glow("h6", bx, by, 60 / i, 0.7, 0.85, 1, 0.5) end
        Disc("h5", bx, by, 26, 0.08, 0.08, 0.1, 1) Disc("h5", bx, by, 21, 0.78, 0.82, 0.9, 1) Disc("h5", bx - 4, by - 4, 7, 1, 1, 1, 1)
        for m = -1, 1, 2 do -- the flippers
            local k = m == side and exp(-((g - 0.5) / 0.12) ^ 2) or 0
            local an = 0.42 - 0.85 * k -- below level, or kicked up
            local ax = cx + m * 180
            local mx, my = ax - m * 46 * cos(an), fy + 46 * sin(an)
            Rect("h2", mx, my, 108, 22, 0.1, 0.05, 0.02, up, m * an)
            Rect("h3", mx, my, 102, 15, 0.86, 0.3, 0.14, up, m * an)
            Disc("h3", ax, fy, 26, 0.1, 0.05, 0.02, up) Disc("h4", ax, fy, 18, 1, 0.8, 0.3, up)
        end
    end
    local head = max(158, cy - size * 0.78 - 26)
    if n > 0 and U < s.done then
        Say((s.nights and "NIGHT " or "RUN ") .. n, cx, head, 42 + 2.5 * n, HEAT[min(6, n)], up, 1 + 0.5 * exp(-b * 9), "c", nil, OUT)
        Crit("+" .. Plural(last.bosses, "boss"):upper(), cx + (n % 2 == 0 and -1 or 1) * (size * 0.5 + 128), cy - 40, 30 + 2 * n, "#ffffff", b, 0.9, 90)
    end
    local days, by = {}, {} -- the days, with a mark a run
    for _, e in ipairs(s.list) do
        local d = DayAt(e.t)
        if not by[d] then by[d] = { t = e.t, from = e.u } days[#days + 1] = by[d] end
        if U >= e.u then by[d][#by[d] + 1] = e end
    end
    for i, d in ipairs(days) do
        local tight = #days > 4
        local y = tight and 200 + (i - 1) * min(46, 400 / #days) or 250 + (i - 1) * 92
        local f = up * Ease((U - d.from + 0.5) / 0.3)
        Say(Day(d.t), 34, y, tight and 20 or 24, GOLD, f, 1, "l", nil, OUT)
        for j, e in ipairs(d) do Icon("h4", s.dg, tight and 196 + (j - 1) * 24 or 50 + (j - 1) * min(37, 200 / #d), tight and y - 6 or y + 38, (tight and 28 or 36) * (1 + 1.2 * exp(-(U - e.u) * 10)), nil, f) end
    end
    if n > 0 then
        Say(Comma(last.sofar + last.mobs * Ease(b / 0.4)), WW - 34, 470, 50, GOLD, up, 1 + 0.12 * exp(-b * 9), "r", nil, OUT)
        Say("monsters dead", WW - 34, 506, 21, INK, up, 1, "r", nil, OUT)
    end
    local c = U - s.done
    if c > 0 then
        Slam(s.title, cx, head, 54, GOLD, c, s.u0 + s.len - 0.3 - s.done, nil, OUT)
        Slam(DgName(s.dg) .. ": " .. s.boss .. " bosses, " .. (s.time < 5400 and Plural(floor(s.time / 60 + 0.5), "minute") or Plural(floor(s.time / 3600 + 0.5), "hour")) .. " inside", cx, 556, 28, INK, c - 0.3, s.u0 + s.len - 0.6 - s.done, nil, OUT)
    end
end
function Draw.arrive(s, a)
    Rect("bg", WW / 2, SH / 2, WW, SH, 0.02, 0.02, 0.04, 0.5 * Ease(a / 0.4))
    Vign(0.45)
    Pins(s.dg, true)
    local px, py = At(s.dg)
    local x, y, k = X(px), Y(py), Ease(a / 0.35)
    Glow("add", x, y, 330, 1, 0.75, 0.3, 0.6 * k)
    for i = 0, 1 do local q = (a - i * 0.3) / 0.8 if q > 0 and q < 1 then Tex("top", ART .. "ring", x, y, 420 - 320 * q, 420 - 320 * q, 1, 0.8, 0.3, 0.8 * q) end end
    Icon("face", s.dg, x, y, Mix(50, 104, k) * (1 + 0.04 * sin(a * 8)))
    Card(WW / 2, 0.78 * Ease((a - 0.3) / 0.15), s.name, 480, 62, s.sub, 530, 25)
    Slam(s.name, WW / 2, 480, 62, GOLD, a - 0.35, 9, nil, OUT)
    Slam(s.sub, WW / 2, 530, 25, INK, a - 0.65, 9, nil, OUT)
    Sky(1)
end
function Draw.trip(s, a)
    local px, py = At(s.dg)
    Inside.Draw(s.e, min(a * s.rate, s.e.trip.L - 0.01), X(px), Y(py), 668, true)
end
-- what FilmEnd.lua draws with
W.kit = { X = X, Y = Y, Tex = Tex, Rect = Rect, Glow = Glow, Disc = Disc, Width = Width, ClassRGB = ClassRGB, HexOf = HexOf, ClassIcon = ClassIcon,
    Pins = Pins, LandAt = LandAt, World = World, Icon = Icon, Vign = Vign, Fits = Fits, Card = Card, Crit = Crit, Sky = Sky, Streaks = Streaks,
    SHAPE = SHAPE, SKULL = SKULL, HEAT = HEAT, FILM = FILM, LAND = LAND, OUT = OUT, GOLD = GOLD, INK = INK, DIM = DIM }

-- Draw film second W.t over the map as D.Map left it. foot: the bar shows.
function W.Frame(x0, y0, k, foot)
    U, S = W.t, W.S
    X0, Y0, K = x0, y0, k
    local on, pool = H.V.on, H.V.pool
    H.V.on, H.V.pool = V.wf, V.words
    for z in pairs(V.used) do V.used[z] = nil end
    V.miniOn = false
    local s = ShotAt(U)
    if s.kind ~= "trip" then Inside.Hide() end
    Draw[s.kind](s, U - s.u0)
    if foot or s.kind ~= "poster" then Foot(s) end
    for _, p in ipairs(POOLS) do Done(V[p]) end
    Done(V.words)
    for z, l in pairs(V.lands) do if l and l.on and not V.used[z] then l.f:Hide() l.on = false end end
    if V.mini and not V.miniOn then V.mini:Hide() end
    H.V.on, H.V.pool = on, pool
    ns.ReplayDice.Tick()
    return s
end
function W.Show(on)
    for _, f in ipairs(V.layers or {}) do f:SetShown(on) end
    -- the replay's own light, bars and panels are away meanwhile; its words'
    -- layer stays, since that's what measures ours
    if on then H.Clear() end
    for i, f in ipairs(H.V.layers) do
        if i <= 7 then f:SetShown(not on) end
        f:SetAlpha(1)
    end
    if not on then
        if V.mini then V.mini:Hide() end
        for _, l in pairs(V.lands) do if l and l.on then l.f:Hide() l.on = false end end
        Inside.Hide()
        ns.ReplayDice.Tick()
        widths = {}
    end
end
