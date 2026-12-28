-- Warpath: FilmPop
-- What pops up on the big map while the days rush by (docs/how-it-works.md,
-- "Your film"): a small card out at sea, a line from it to the spot, and the
-- land lit up. Joe, 2026-12-28: "I have to understand WHERE and WHY the
-- animation is playing": each says what happened and where, on its day, and
-- nothing goes in that can't. It never holds the film up: the days go by under
-- it as fast as ever at 1x. At 2x they do too, no faster, so it can be read.
local ADDON, ns = ...
local W, D, H, Pick, Plan = ns.Film, ns.ReplayDraw, ns.ReplayHud, ns.FilmPick, ns.ReplayPlan
local kit = W.kit
local WW, Rnd, C01, ART = D.W, D.Rnd, D.C01, D.ART
local X, Y, Tex, Rect, Glow, Disc, Fits = kit.X, kit.Y, kit.Tex, kit.Rect, kit.Glow, kit.Disc, kit.Fits
local Say = H.Say
local SKULL, LAND, OUT, GOLD, INK = kit.SKULL, kit.LAND, kit.OUT, kit.GOLD, kit.INK
local sin, cos, pi, exp, floor, min, max, abs, sqrt = math.sin, math.cos, math.pi, math.exp, math.floor, math.min, math.max, math.abs, math.sqrt
local function Mix(a, b, g) return a + (b - a) * g end
local function Ease(g) g = C01(g) return g * g * (3 - 2 * g) end
local function Back(g) g = C01(g) local c = 1.9 return 1 + (c + 1) * (g - 1) ^ 3 + c * (g - 1) ^ 2 end
-- a line with round ends, dark round it; a filled box the same way
local function Bar(p, x1, y1, x2, y2, w, r, g, b, a)
    local len, an = sqrt((x2 - x1) ^ 2 + (y2 - y1) ^ 2), -math.atan2(y2 - y1, x2 - x1)
    Rect(p, (x1 + x2) / 2, (y1 + y2) / 2, len, w, r, g, b, a, an)
end
local function Boxed(p, q, x, y, w, h, r, g, b, a, o)
    o = o or 3
    Rect(p, x, y, w + 2 * o, h + 2 * o, 0.07, 0.04, 0.02, a)
    Rect(q, x, y, w, h, r, g, b, a)
end
local function Item(x, y, s, icon, q, a) -- an item's picture in its quality's frame
    local c = ({ [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 }, [4] = { 0.64, 0.21, 0.93 } })[q] or { 1, 1, 1 }
    Rect("h5", x, y, s + 8, s + 8, 0.05, 0.03, 0.02, a)
    Rect("h5", x, y, s + 4, s + 4, c[1], c[2], c[3], a)
    Tex("h7", icon, x, y, s, s, 1, 1, 1, a, .07, .93, .07, .93)
    return c
end

kit.Mix, kit.Ease, kit.Back, kit.Bar, kit.Boxed, kit.Item = Mix, Ease, Back, Bar, Boxed, Item
local U = 0 -- the wall clock, for what flickers

---------------------------------------------------------------------------
-- The little scenes: b seconds in, T long, k its size (0 to 1, with a bounce), x, y the floor under it
---------------------------------------------------------------------------
local Pop = {}
function Pop.loot(e, b, T, k, x, y) -- a chest bursts open
    local open = Back((b - 0.28) / 0.22)
    local w, h = 62 * k, 30 * k
    if b > 0.28 then
        local g = Ease((b - 0.28) / 0.15) * Ease((T - b) / 0.3)
        for i = -1, 1 do Tex("h6", ART .. "beam", x + i * 16, y - 62, 46, 120, 1, 0.8, 0.3, 0.5 * g, 0, 1, 0, 1, -i * 0.28) end
        Glow("h6", x, y - 32, 170, 1, 0.75, 0.3, 0.8 * g)
    end
    Boxed("h3", "h4", x, y - h / 2, w, h, 0.47, 0.27, 0.12, 1)
    Rect("h4", x, y - h / 2, 9 * k, h, 0.95, 0.75, 0.25, 1)
    local lh = Mix(16, 7, C01(open)) * k
    local ly = y - h - Mix(8, 17, open) * k
    Boxed("h3", "h4", x, ly, w + 4, lh, 0.56, 0.33, 0.15, 1)
    Rect("h4", x, ly, 9 * k, lh, 1, 0.82, 0.3, 1)
    if b > 0.3 then
        local g = Back((b - 0.3) / 0.35)
        local yy = y - 30 - 58 * g + 3 * sin(U * 5)
        Item(x, yy, 46 * C01(0.4 + 0.6 * g), e.icon, e.q, 1)
        for i = 1, 10 do
            local an, q = -pi / 2 + (Rnd(i * 7 + 1) - 0.5) * 2.4, b - 0.3
            Disc("h5", x + cos(an) * 105 * q, y - 36 + sin(an) * 150 * q + 190 * q * q, 8, 1, 0.82, 0.25, 1 - q / 0.8)
        end
    end
end
local function Mug(x, y, s, lean, side)
    local c, n = cos(lean), sin(lean)
    local function P(dx, dy) return x + (dx * c + dy * n) * s, y + (-dx * n + dy * c) * s end
    local hx, hy = P(side * 23, 2)
    Disc("h3", hx, hy, 32 * s, 0.07, 0.04, 0.02, 1) Disc("h3", hx, hy, 26 * s, 0.75, 0.62, 0.3, 1) Disc("h3", hx, hy, 13 * s, 0.35, 0.28, 0.2, 1)
    Rect("h3", x, y, 38 * s, 50 * s, 0.07, 0.04, 0.02, 1, lean)
    Rect("h4", x, y, 32 * s, 44 * s, 0.55, 0.32, 0.13, 1, lean)
    for _, d in ipairs({ -14, 14 }) do local bx, by = P(0, d) Rect("h5", bx, by, 33 * s, 6 * s, 0.85, 0.7, 0.35, 1, lean) end
    for i = -1, 1 do local fx, fy = P(i * 12, -25 - (i == 0 and 4 or 0)) Disc("h5", fx, fy, 22 * s, 1, 0.97, 0.88, 1) end
end
function Pop.mugs(e, b, T, k, x, y) -- cheers
    local g = b < 0.42 and Ease(b / 0.42) or 1
    local jolt = b > 0.42 and exp(-(b - 0.42) * 9) * sin((b - 0.42) * 40) * 5 or 0
    local d = Mix(74, 24, g ^ 3) + jolt
    y = y - 34
    Mug(x - d, y, k, -Mix(0.35, -0.24, g ^ 3), -1)
    Mug(x + d, y, k, Mix(0.35, -0.24, g ^ 3), 1)
    local q = b - 0.42
    if q > 0 then
        Glow("h6", x, y - 22, 150, 1, 0.9, 0.6, 1 - q / 0.35)
        for i = 1, 14 do
            local an = -pi / 2 + (Rnd(i * 3) - 0.5) * 2.7
            local v = 90 + 120 * Rnd(i * 5)
            Disc("h7", x + cos(an) * v * q, y - 26 + sin(an) * v * q + 260 * q * q, 6 + 6 * Rnd(i), 1, 0.97, 0.88, 1 - q / 0.7)
        end
    end
end
function Pop.fire(e, b, T, k, x, y) -- quiet days, by the fire
    Glow("h3", x, y - 14, 210 * k * (1 + 0.06 * sin(U * 13)), 1, 0.5, 0.12, 0.55)
    local tx = x - 52 * k -- the tent
    for i = 0, 9 do local w = (10 - i) / 10 Rect("h3", tx, y - 3 - i * 5 * k, (66 * w + 6) * k, 6 * k, 0.07, 0.04, 0.02, 1) end
    for i = 0, 8 do local w = (9.4 - i) / 10 Rect("h4", tx, y - 4 - i * 5 * k, 62 * w * k, 5.4 * k, 0.72 - 0.02 * i, 0.55 - 0.02 * i, 0.32, 1) end
    for i = 0, 5 do Rect("h5", tx, y - 4 - i * 5 * k, (18 - 3 * i) * k, 5.4 * k, 0.14, 0.09, 0.05, 1) end
    for m = -1, 1, 2 do Rect("h4", x + 12, y - 3, 44 * k, 10 * k, 0.07, 0.04, 0.02, 1, m * 0.35) Rect("h5", x + 12, y - 3, 40 * k, 6 * k, 0.45, 0.25, 0.1, 1, m * 0.35) end
    for i = 1, 7 do -- flames
        local q = (U * 1.7 + Rnd(i * 7)) % 1
        local s = (30 - 24 * q) * k
        Disc("h6", x + 12 + (Rnd(i * 3) - 0.5) * 20 * (1 - q) * k, y - 9 - 40 * q * k, s, 1, Mix(0.75, 0.2, q), 0.12, 0.9 * (1 - q))
    end
    for i = 0, 2 do -- fast asleep
        local q = (b * 0.75 + i / 3) % 1
        Say("Z", tx + 12 + 34 * q + 5 * sin(q * 9), y - 52 * k - 44 * q, floor(15 + 13 * q), "#ffffff", Ease(q / 0.2) * Ease((1 - q) / 0.4) * k, 1, "c", nil, OUT)
    end
end
function Pop.ghost(e, b, T, k, x, y) -- the run back to your body
    local d = 1
    local g = b / T
    x = x - 78
    local gx = x + 162 * g
    local gy = y - 26 - 9 * abs(sin(b * 11))
    Rect("h3", x, y - 12, 30 * k, 36 * k, 0.07, 0.04, 0.02, 1) Rect("h4", x, y - 12, 25 * k, 31 * k, 0.55, 0.57, 0.6, 1)
    Disc("h3", x, y - 29 * k, 30 * k, 0.07, 0.04, 0.02, 1) Disc("h4", x, y - 29 * k, 25 * k, 0.55, 0.57, 0.6, 1)
    Rect("h5", x, y - 22 * k, 4, 18 * k, 0.25, 0.26, 0.3, 1) Rect("h5", x, y - 26 * k, 13 * k, 4, 0.25, 0.26, 0.3, 1)
    for i = 1, 6 do Glow("h6", gx - d * i * 13, gy + 8 + 5 * sin(b * 14 - i), 52 - 6 * i, 0.4, 0.75, 1, 0.5 - 0.07 * i) end
    Glow("h6", gx, gy, 92, 0.4, 0.75, 1, 0.8)
    Tex("h7", SKULL, gx, gy, 44 * k, 44 * k, 0.72, 0.88, 1, 0.95, d < 0 and 1 or 0, d < 0 and 0 or 1)
end
function Pop.flag(e, b, T, k, x, y) -- a land you had never been to
    local drop = b < 0.16 and -130 * (1 - (b / 0.16) ^ 2) or 0
    x = x - 34
    local top = y - 92 + drop
    if b >= 0.16 and b < 0.7 then for i = 1, 9 do local an, q = Rnd(i * 5) * 6.28, b - 0.16 Glow("h3", x + cos(an) * 90 * q, y + sin(an) * 34 * q, 40, 0.65, 0.55, 0.4, 0.6 * (1 - q / 0.54)) end end
    Rect("h3", x, (y + top) / 2 + drop * 0, 9, y - top + drop + 2, 0.07, 0.04, 0.02, 1) Rect("h4", x, (y + top) / 2, 5, y - top + drop, 0.6, 0.42, 0.2, 1)
    local w = 74 * Ease((b - 0.1) / 0.25)
    for i = 0, 7 do -- the cloth, waving
        local sx, sy = x + 4 + (i + 0.5) * w / 8, top + 20 + 4 * sin(b * 9 - i * 0.8) * i / 7
        Rect("h3", sx, sy, w / 8 + 1.5, 46, 0.07, 0.04, 0.02, 1)
        local l = 0.82 + 0.18 * cos(b * 9 - i * 0.8)
        Rect("h4", sx, sy, w / 8 + 1, 40, 0.72 * l, 0.1 * l, 0.07 * l, 1)
    end
    if w > 40 then Tex("h5", ART .. "bang", x + 4 + w / 2, top + 21, 34, 34) end
end
function Pop.dice(e, b, T, k, x, y) -- a roll worth a cheer
    local g = C01(b / 0.5)
    local dx, dy = Mix(-84, 0, g), -30 - 60 * abs(cos(g * pi * 1.5)) * (1 - g)
    local s = 84
    Glow("h3", x + dx, y, 60, 0, 0, 0, 0.5)
    if g >= 1 then Glow("h6", x, y - 30, 190, 1, 0.8, 0.3, exp(-(b - 0.5) * 3)) end
    Tex("h5", ART .. "die", x + dx, y + dy, s, s, 1, 0.82, 0.25, 1, 0, 1, 0, 1, (1 - g) * 9)
    if g >= 1 then
        Say(e.n, x, y - 21, 25, "#3a1c08", 1, 1 + 0.6 * exp(-(b - 0.5) * 12), "c", nil, "")
    end
end
function Pop.monsters(e, b, T, k, x, y) -- claws, and how many
    for i = 0, 2 do
        local q = C01((b - 0.06 * i) / 0.12)
        if q > 0 then Tex("h6", ART .. "slash", x - 26 + 26 * i, y - 40, 120 * q, 15, 1, 0.25, 0.1, Ease((0.75 - b) / 0.3), 0, 1, 0, 1, 1.1) end
    end
    if b > 0.15 then
        local n = floor(e.n * Ease((b - 0.15) / 0.6))
        Say("+" .. n, x, y - 30, 46, "#ff8a3c", 1, 1 + 0.3 * exp(-(b - 0.15) * 9), "c", nil, OUT)
    end
end

---------------------------------------------------------------------------
-- Which ones, and when: worked out once the film has its pace (W.Make)
---------------------------------------------------------------------------
-- how much each is wanted; one seen lately is wanted less
local RANK = { loot = 6.6, fire = 6, dice = 5.8, mugs = 4.5, flag = 4, ghost = 3.4, monsters = 3 }
-- its sounds: { seconds in, kit, level, length }
local SOUND = {
    loot = { { 0.25, 891, .6 }, { 0.35, 120, .5 }, { 0.47, 120, .5 }, { 0.59, 120, .5 } },
    mugs = { { 0.40, 987, .75 }, { 0.42, 957, .25 } },
    flag = { { 0.16, 985, .8 } },
    dice = { { 0.17, 981, .5 }, { 0.33, 985, .5 }, { 0.50, 981, .7 }, { 0.55, 888, .3, 1.4 } },
    monsters = { { 0, 158, .25 }, { 0.08, 160, .25 } },
    ghost = { { 0, 6595, .22, 1.2 } }, fire = {},
}
local QUAL = { [2] = "#1eff00", [3] = "#4aa3ff", [4] = "#c77dff", [5] = "#ff8000" }
local function Link(item) -- an item link's quality and name
    return tonumber(item:match("|cnIQ(%d)") or 2), item:match("|h%[(.-)%]") or item:match("%[(.-)%]")
end
local function IconOf(id)
    local ok, tex = pcall(function() return C_Item.GetItemIconByID(id) end)
    return ok and tex and tex ~= 0 and tex or nil
end
W.Link, W.IconOf, W.QUAL = Link, IconOf, QUAL

local function Candidates(db, S)
    local l, last = {}, nil
    local function Add(kind, t, at, title, e) -- at: { land, x, y, the words for it }
        if not at or not at[2] then return end
        e = e or {}
        e.kind, e.t, e.z, e.px, e.py, e.place, e.title = kind, t, at[1], at[2], at[3], at[4], title
        l[#l + 1] = e
    end
    local function Door(dg)
        local x, y = W.At(dg)
        local d = Pick.DOOR[dg]
        if d then return { d[1], x, y, W.DgName(dg) } end
    end
    local function Of(e) if e.kind == "run" then return Door(e.dg) elseif e.z and e.px then return { e.z, e.px, e.py, W.Zone(e.z) } end end
    for _, e in ipairs(S.E) do
        if e.kind == "run" and e.mobs >= 100 then Add("monsters", e.t + 60, Door(e.dg), W.Comma(e.mobs) .. " monsters killed", { n = e.mobs })
        elseif e.kind == "death" and not e.used then
            Add("ghost", e.t, Of(e), e.n and "Killed by " .. e.n or e.pvp and "Killed by a player" or "You died")
        elseif e.kind == "land" and Plan.Rect(e.z) and e.z ~= 2482 then -- the land itself, not where its edge was crossed
            local r = Plan.Rect(e.z)
            Add("flag", e.t, { e.z, r.x + r.w / 2, r.y + r.h / 2, W.Zone(e.z) }, "First time here")
        end
        local at = Of(e)
        if at then
            if last and e.t - last.t > 2.2 * 86400 then
                Add("fire", last.t + 0.45 * (e.t - last.t), { last.at[1], last.at[2], last.at[3], "last seen: " .. last.at[4] }, floor((e.t - last.t) / 86400) .. " quiet days")
            end
            last = { t = e.t + (e.len or 0), at = at }
        end
    end
    local seen = {}
    for _, d in ipairs(db.deeds or {}) do
        if (d.k == "roll" and d.roll or d.k == "gear") and d.item and not seen[d.id or d.item] then
            local q, name = Link(d.item)
            local tex = d.id and IconOf(d.id)
            local at = d.dg and Door(d.dg)
            if not at and d.z and Plan.Rect(d.z) and d.z ~= 2482 then
                local r = Plan.Rect(d.z)
                at = { d.z, r.x + r.w / 2, r.y + r.h / 2, W.Zone(d.z) }
            end
            if name and at and (d.k == "gear" and q >= 3 or d.k == "roll" and d.roll >= 85) then
                seen[d.id or d.item] = true
                if tex then Add("loot", d.t, at, name, { icon = tex, q = q, color = QUAL[q], w = (q - 3) * 0.8 }) end
                if d.k == "roll" and d.roll >= 90 then Add("dice", d.t, at, d.roll == 100 and "A perfect 100!" or "Rolled a " .. d.roll .. "!", { n = tostring(d.roll) }) end
            end
        end
    end
    -- a mug has no place of its own: where you were just before or after, or it stays out
    for i = 1, #(ns.Mugs and ns.Mugs.ReadLog and db.mugs and db.mugs.log or {}) do
        local m = ns.Mugs.ReadLog(i)
        if m and m.dir == "r" and m.who ~= "" then
            local near
            for _, e in ipairs(S.E) do if abs(e.t - m.t) < 1200 and Of(e) and (not near or abs(e.t - m.t) < abs(near.t - m.t)) then near = e end end
            if near then Add("mugs", m.t, Of(near), "A mug from " .. m.who:match("^%S+")) end
        end
    end
    return l
end

local function After(u, sec) return W.AtClock(W.Clock(u) + sec) end -- the film second this many real ones after u
function W.Pops(db, S)
    S.pops = {}
    local all, had = Candidates(db, S), {}
    local skip = {} -- what a full-screen scene tells already
    for _, c in ipairs(S.cut) do if c.form == "fair" then skip[c.kind == "ghost" and "ghost" or c.kind == "slots" and "loot" or "-"] = c.day end end
    for i, s in ipairs(S.shots) do
        if s.play then W.Steady(S, s.u0, s.u0 + s.len) end -- a side show is there to be watched: 2x leaves it alone
        if s.kind == "lapse" and s.len > 2 then
            local was, nxt = S.shots[i - 1], S.shots[i + 1]
            -- from when the camera is back up, until the next land is about to rise
            local a, z = s.u0 + (was and (was.kind == "zone" or was.kind == "montage") and 0.45 or 0.15), s.u0 + s.len + (nxt and nxt.kind == "stage" and 0.6 or -0.05)
            local t0, t1 = W.TimeAt(s.u0), W.TimeAt(s.u0 + s.len)
            local l, take = {}, {}
            for _, e in ipairs(all) do
                local d = W.DayAt(e.t)
                if e.t >= t0 and e.t <= t1 and not e.u and d ~= skip[e.kind == "dice" and "loot" or e.kind] then l[#l + 1] = e end
            end
            while #l > 0 do
                local bi, bv
                for i, e in ipairs(l) do
                    local v = RANK[e.kind] + (e.w or 0) - 2.4 * (had[e.kind] or 0)
                    if not bv or v > bv then bi, bv = i, v end
                end
                local e = table.remove(l, bi)
                local T = min(3, 0.42 + 0.042 * (#e.title + #e.place))
                -- where it comes by; a little later if something's in the way
                local lo, hi = s.u0, s.u0 + s.len
                for _ = 1, 24 do local m = (lo + hi) / 2 if W.TimeAt(m) < e.t then lo = m else hi = m end end
                local want = max(a, lo)
                local u = want
                for _, o in ipairs(take) do if o.kind == e.kind and o.place == e.place then u = 1e9 end end -- said once
                while u <= want + 1.8 do
                    local to, clear = After(u, T), nil
                    if to > z then break end
                    local lane = { true, true }
                    for _, v in ipairs(s.ev) do if v.paint and v.open and to > v.u - 0.1 and u < v.u + v.paint + 0.05 then clear = v.u + v.paint + 0.06 end end
                    for _, o in ipairs(take) do
                        if u < o.to and to > o.u then lane[o.lane] = false end
                        if abs(u - o.u) < 1.1 then clear = max(clear or 0, o.u + 1.1) end -- one starts at a time
                        if u < o.to and to > o.u and (o.kind == e.kind or o.t == e.t) then clear = max(clear or 0, o.to) end
                    end
                    if not clear and (lane[1] or lane[2]) then
                        local up = (e.py - W.WORLD[2]) * WW / W.WORLD[3] < 0 and 1 or 2 -- the half it's in
                        e.lane = lane[up] and up or 3 - up
                        e.u, e.to, e.T = u, to, T
                        break
                    end
                    u = clear and max(clear, u + 0.05) or u + 0.1
                end
                if e.u then
                    take[#take + 1] = e
                    S.pops[#S.pops + 1] = e
                    had[e.kind] = (had[e.kind] or 0) + 1
                    W.Steady(S, e.u, e.to)
                    for _, q in ipairs(SOUND[e.kind]) do S.cue[#S.cue + 1] = { W.AtClock(W.Clock(e.u) + q[1]), "kit", { q[2], q[3], q[4], 300 } } end
                end
            end
            for k in pairs(had) do had[k] = had[k] * 0.75 end
        end
    end
    table.sort(S.pops, function(p, q) return p.u < q.u end)
end

---------------------------------------------------------------------------
-- Drawing them
---------------------------------------------------------------------------
local CW, CH = 268, 176 -- a card
local CX, CY = 497, { 214, 458 }
local function Card(e, b)
    local T = e.T
    local k = max(0.02, Back(b / 0.22) * (b > T - 0.16 and 1 - ((b - T + 0.16) / 0.16) ^ 2 or 1))
    local al = Ease(b / 0.12) * Ease((T - b) / 0.16)
    local cx, cy = CX, CY[e.lane]
    local x, y = X(e.px), Y(e.py)
    -- where: the land lit, a ring on the spot, and a line to it
    local r = Plan.Rect(e.z)
    if r and kit.SHAPE[e.z] and e.z ~= 2482 then
        local w = X(1) - X(0)
        Tex("top", LAND .. e.z, X(r.x + r.w / 2), Y(r.y + r.h / 2), r.w * w, r.h * w, 1, 0.75, 0.25, (0.34 + 0.1 * sin(b * 7)) * al)
    end
    local side = x < cx and -1 or 1
    local g = Ease(b / 0.2)
    local ex, ey = cx + side * CW / 2 * min(1, k), cy
    local lx, ly = Mix(ex, x, g), Mix(ey, y, g)
    Bar("h0", ex, ey, lx, ly, 8, 0.07, 0.04, 0.02, al)
    Bar("h1", ex, ey, lx, ly, 4, 1, 0.82, 0.3, al)
    Disc("h0", lx, ly, 21, 0.07, 0.04, 0.02, al) Disc("h1", lx, ly, 14, 1, 0.82, 0.3, al)
    local q = (b * 0.9) % 1
    if b > 0.2 then Tex("top", ART .. "ring", x, y, 30 + 90 * q, 30 + 90 * q, 1, 0.82, 0.35, 0.9 * (1 - q) * al) end
    -- why: the little scene, what happened, and where and when
    Rect("h0", cx, cy, (CW + 12) * k, (CH + 12) * k, 0.07, 0.04, 0.02, al)
    Rect("h1", cx, cy, (CW + 6) * k, (CH + 6) * k, 0.85, 0.68, 0.33, al)
    Rect("h2", cx, cy, CW * k, CH * k, 0.1, 0.075, 0.055, al)
    if b < 0.1 or b > T - 0.12 then return end
    Rect("h2", cx, cy + 30, CW - 36, 2, 0.45, 0.33, 0.16, al)
    Pop[e.kind](e, b - 0.1, T, C01(k), cx, cy + 27)
    Say(e.title, cx, cy + 56, Fits(e.title, 23, CW - 18), e.color or GOLD, al, 1, "c", nil, OUT)
    Say(e.place, cx, cy + 78, Fits(e.place, 17, CW - 18), INK, al, 1, "c", nil, OUT)
end
function W.DrawPops(film)
    for _, e in ipairs(W.S.pops or {}) do
        if e.u > film then break end
        if film < e.to then
            U = W.Clock(film) - W.Clock(e.u)
            Card(e, U)
        end
    end
end
