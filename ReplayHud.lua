-- Warpath: ReplayHud
-- What the replay lays over its map (docs/design/replay-build.md): the grey
-- of a death, the edges of the screen, flashes, the letterbox of a fight,
-- the words that land, the running statistics, the roll of names and the
-- end card. In stage units (ReplayDraw.lua), from the mock's paint.js.
local ADDON, ns = ...
local C = ns.C
local Plan, D = ns.ReplayPlan, ns.ReplayDraw

local H = {}
ns.ReplayHud = H

local W, ART = D.W, D.ART
local C01, Rnd, Hex, Take, Done, Box, Pool = D.C01, D.Rnd, D.Hex, D.Take, D.Done, D.Box, D.Pool
local Clamp, Ease, Mix = Plan.Clamp, Plan.Ease, Plan.Mix
local floor, sin, cos, exp, abs, min, max = math.floor, math.sin, math.cos, math.exp, math.abs, math.min, math.max
local FRIZ, MORPH = "Fonts\\FRIZQT__.TTF", "Fonts\\MORPHEUS.TTF"
local TIMES = "\195\151" -- the multiplication sign
local MORE = "\226\128\166"
local DOT = "   \194\183   " -- a middle dot, spaced

local V = { seen = {} }
H.V = V

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

-- A word is a font string in a frame of its own, so it can be scaled.
local function NewWord(parent)
    local f = CreateFrame("Frame", nil, parent)
    f:SetSize(1, 1)
    f.fs = f:CreateFontString(nil, "OVERLAY")
    f.fs:SetFont(FRIZ, 14, "OUTLINE")
    f.fs:SetShadowColor(0, 0, 0, 0.8)
    f.fs:SetShadowOffset(1, -1)
    return f
end

-- Text with its baseline at y (as the mock places it), scaled by k about
-- its anchor. how: "c" centred, "l" from x, "r" to x.
local function Say(text, x, y, size, color, alpha, k, how, face, flags)
    if not text or text == "" or alpha <= 0.004 then return end
    local w = Take(V.pool or V.words)
    local fs = w.fs
    face, flags, how, k = face or FRIZ, flags or (size >= 24 and "THICKOUTLINE" or "OUTLINE"), how or "c", k or 1
    if w.face ~= face or w.size ~= size or w.flags ~= flags then
        fs:SetFont(face, size, flags)
        w.face, w.size, w.flags = face, size, flags
    end
    if w.how ~= how then
        fs:ClearAllPoints()
        fs:SetPoint(how == "l" and "LEFT" or how == "r" and "RIGHT" or "CENTER", w, "CENTER")
        fs:SetJustifyH(how == "l" and "LEFT" or how == "r" and "RIGHT" or "CENTER")
        w.how = how
    end
    fs:SetText(text)
    local r, g, b = Hex(color)
    fs:SetTextColor(r, g, b, 1)
    w:SetAlpha(C01(alpha))
    k = max(0.05, k)
    w:SetScale(k)
    w:ClearAllPoints()
    w:SetPoint("CENTER", V.stage, "TOPLEFT", x / k, -(y - size * 0.34) / k)
    return w
end
H.Say = Say

-- How wide text is at size, in stage units (a hidden font string measures).
local function Width(text, size, face)
    local fs = V.measure
    face = face or FRIZ
    if V.mface ~= face or V.msize ~= size then
        fs:SetFont(face, size, "THICKOUTLINE")
        V.mface, V.msize = face, size
    end
    fs:SetText(text)
    return fs:GetStringWidth() or (#text * size * 0.6)
end

-- Words that land: big, then settle with a small bounce. The opening size
-- is capped so a long name still fits the width.
local function Slam(s, x, y, size, color, a, dur, face)
    if not s or s == "" or a < 0 or a > dur then return end
    local from = Clamp(W * 0.96 / max(1, Width(s, size, face)), 1, 2.6)
    local k = a < 0.13 and Mix(from, 0.94, (a / 0.13) ^ 2) or a < 0.22 and Mix(0.94, 1, (a - 0.13) / 0.09) or 1
    Say(s, x, y, size, color, C01(a / 0.06) * Ease((dur - a) * 5), k, "c", face)
end
H.Slam = Slam

-- A torn strip behind the words
local function Band(y, h, color, a, dur)
    if a < 0 or a > dur then return end
    local w = Ease(a * 9) * W * 0.62
    if w < 1 then return end
    local t = Take(V.bands)
    t:SetTexture(ART .. "band")
    Box(t, V.bands.f, W / 2, y + h / 2, 2 * w, h * 1.25)
    local r, g, b = Hex(color)
    t:SetVertexColor(r, g, b, 0.84 * Ease((dur - a) * 5))
end

-- a number that just changed swells
local function Bump(v, key, u, fx)
    local o = V.seen[key]
    if not o then o = { v = v, u = -9 } V.seen[key] = o end
    if o.v ~= v then o.v, o.u = v, u end
    local a = u - o.u
    return (a >= 0 and a < 0.5 and fx) and 1 + 0.7 * exp(-a * 9) or 1
end

---------------------------------------------------------------------------
-- Frames
---------------------------------------------------------------------------

local function Panel(parent)
    local p = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    p:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 12,
        insets = { left = 3, right = 3, top = 3, bottom = 3 },
    })
    p:SetBackdropColor(0.055, 0.04, 0.024, 0.8)
    p:SetBackdropBorderColor(0.63, 0.49, 0.24, 0.9)
    p:Hide()
    return p
end

local function Place(f, x, y, w, h)
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", V.stage, "TOPLEFT", x, -y)
    f:SetSize(w, h)
    f:Show()
end

function H.Build(stage, L)
    V.stage = stage
    V.layers = {}
    local function Layer(lv)
        local f = CreateFrame("Frame", nil, stage)
        f:SetAllPoints(stage)
        f:SetFrameLevel(L + lv)
        V.layers[#V.layers + 1] = f
        return f
    end
    local veil = Layer(20)
    V.veil = veil:CreateTexture(nil, "BACKGROUND")
    V.veil:SetAllPoints(veil)
    V.vig = veil:CreateTexture(nil, "BORDER")
    V.vig:SetTexture(ART .. "vignette")
    V.vig:SetAllPoints(veil)
    V.hot = veil:CreateTexture(nil, "BORDER", nil, 1)
    V.hot:SetTexture(ART .. "vignette")
    V.hot:SetAllPoints(veil)
    V.eye = veil:CreateTexture(nil, "ARTWORK")
    V.eye:SetTexture(ART .. "iris")
    V.lids = {}
    for i = 1, 4 do
        V.lids[i] = veil:CreateTexture(nil, "ARTWORK")
        V.lids[i]:SetColorTexture(0.024, 0.02, 0.04, 1)
    end
    V.motes = Pool(veil, "tex", "OVERLAY", 0, "ADD")
    V.flash = veil:CreateTexture(nil, "OVERLAY", nil, 2)
    V.flash:SetAllPoints(veil)
    local bars = Layer(21)
    V.top = bars:CreateTexture(nil, "ARTWORK")
    V.bottom = bars:CreateTexture(nil, "ARTWORK")
    for _, t in ipairs({ V.top, V.bottom }) do t:SetColorTexture(0.031, 0.024, 0.016, 1) end
    local words = Layer(22)
    V.bands = Pool(words, "tex", "BACKGROUND")
    -- the panels, their marks and words; the end's dark over them; then
    -- the words that land, over everything
    local panels = Layer(23)
    V.stats, V.roll = Panel(panels), Panel(panels)
    local marks = Layer(25)
    V.marks = Pool(marks, "tex", "OVERLAY")
    V.rows = Pool(marks, "tex", "ARTWORK")
    V.pwords = Pool(marks, "word")
    V.pwords.make = NewWord
    local dark = Layer(27)
    V.endVeil = dark:CreateTexture(nil, "ARTWORK")
    V.endVeil:SetAllPoints(dark)
    local wordFrames = Layer(28)
    V.words = Pool(wordFrames, "word")
    V.words.make = NewWord
    V.measure = wordFrames:CreateFontString(nil, "OVERLAY")
    V.measure:SetFont(FRIZ, 14, "THICKOUTLINE")
    V.measure:SetAlpha(0)
end

---------------------------------------------------------------------------
-- What the words say
---------------------------------------------------------------------------

local ORD = { "Once", "Twice", "Three times", "Four times" }
local function Ord(n) return ORD[n] or (n .. " times") end
local FALL = { "A LONG WAY DOWN", "GRAVITY AGAIN", "GRAVITY WINS, THREE NIL" }

local function ClassHex(c)
    local col = c and RAID_CLASS_COLORS and RAID_CLASS_COLORS[c]
    if not col then return "#ffffff" end
    return ("#%02x%02x%02x"):format(floor(col.r * 255 + 0.5), floor(col.g * 255 + 0.5), floor(col.b * 255 + 0.5))
end

-- The score with one foe, after this event (vk, vd: your kills of them,
-- theirs of you).
local function Score(e)
    local k, d = e.vk or 0, e.vd or 0
    if k > d then return ("You lead %d to %d"):format(k, d) end
    if k == d then return ("All square, %d to %d"):format(k, d) end
    return ("They lead %d to %d"):format(d, k)
end

local function Tell(e, a, SH)
    local y = SH - 112
    if e.kind == "kill" then
        local again = (e.vk or 0) > 1
        Band(y - 44, 62, again and "#6d1208" or e.run >= 5 and "#8a4a05" or "#3d0d08", a, 1.75)
        Slam((e.n or "An enemy"):upper() .. (again and " AGAIN" or " FALLS"), W / 2, y + 2, 44, ClassHex(e.c), a, 1.75)
        Slam(again and (Ord(e.vk) .. " tonight") or e.tag == "first" and "First blood on this player" or "",
            W / 2, y + 36, 20, "#ffd98a", a - 0.16, 1.55)
        if e.run > 1 then
            Slam(e.run .. " IN A ROW", W / 2, 150, 30 + e.run * 4, e.run >= 5 and "#ff9a1f" or "#ffd100", a - 0.3, 1.35)
        end
    elseif e.kind == "death" then
        local back = e.n and (e.vk or 0) > 0
        local over = (e.ended or 0) > 2 and ("your streak of " .. e.ended .. " is over") or ""
        Band(y - 44, 62, "#000000", a, 2.2)
        Slam(back and (e.n:upper() .. " STRIKES BACK") or e.n and (e.n:upper() .. " ENDS YOU") or "YOU FALL",
            W / 2, y + 2, 44, "#ff4a3a", a, 2.2)
        local sub = back and (Score(e) .. (over ~= "" and (", but " .. over) or ""))
            or (over ~= "" and (over:sub(1, 1):upper() .. over:sub(2)) or "")
        Slam(sub, W / 2, y + 36, 20, "#ffb3a8", a - 0.2, 1.95)
    else
        Band(y - 40, 54, "#2b2620", a, 1.5)
        if e.fell then
            Slam(FALL[e.nth] or "GRAVITY WINS", W / 2, y, 38, "#e2dccf", a, 1.5)
            Slam("A fall. Not counted.", W / 2, y + 32, 18, "#c9c0ae", a - 0.15, 1.35)
        else
            Slam(e.cause and ("SLAIN BY " .. tostring(e.cause):upper()) or "YOU DIE", W / 2, y, 38, "#e2dccf", a, 1.5)
            Slam("No enemy player. Not counted.", W / 2, y + 32, 18, "#c9c0ae", a - 0.15, 1.35)
        end
    end
end

local function Span(s)
    if s < 5400 then return floor(s / 60 + 0.5) .. " minutes" end
    return (("%.1f"):format(s / 3600):gsub("%.0$", "")) .. " hours"
end

local function Name(z) return ns.MapName(z) end

-- How you got there: a card at the foot, and for a jump an eye of light
-- that closes on you and opens somewhere else.
local function Trip(me, u, X, Y, SH)
    local h = me.h
    if not h or h.kind == "spirit" then return end
    local a, dur = u - h.u0, h.u1 - h.u0
    local f = a / dur
    local cardA = Ease(a * 5) * Ease((dur - a) * 4)
    local trip = Name(h.from) .. " to " .. Name(h.to)
    local function Card(big, small)
        Say(big, W / 2, SH - 92, 30, "#ffd100", cardA, 1, "c")
        Say(small, W / 2, SH - 60, 19, "#efe2c2", cardA, 1, "c")
    end
    if h.kind == "zeppelin" then return Card("BY ZEPPELIN", trip) end
    if h.kind == "boat" then return Card("BY SHIP", trip) end
    if h.kind == "later" then return Card(Span(h.gap):upper() .. " LATER") end
    local hearth = h.kind == "hearth"
    local x, y = X + me.x * V.k, Y + me.y * V.k
    local o = f < 0.5 and Ease(f / 0.46) or Ease((1 - f) / 0.42)
    -- the eye: a soft hole round you in a dark veil
    local r = Mix(760, 6, o)
    local dark = 0.94 * Ease(o * 1.6)
    local eye, lids = V.eye, V.lids
    local d = r * 2 / 0.88 -- the iris's hole is 0.44 of its side
    Box(eye, V.veil:GetParent(), x, y, d, d)
    eye:SetVertexColor(0.024, 0.02, 0.04, dark)
    eye:Show()
    local L, R, T, B = x - d / 2, x + d / 2, y - d / 2, y + d / 2
    local SHh = SH
    local rects = { { -10, -10, W + 10, T }, { -10, B, W + 10, SHh + 10 }, { -10, T, L, B }, { R, T, W + 10, B } }
    for i, q in ipairs(rects) do
        local lid = lids[i]
        if q[3] > q[1] and q[4] > q[2] then
            lid:ClearAllPoints()
            lid:SetPoint("TOPLEFT", V.stage, "TOPLEFT", q[1], -q[2])
            lid:SetPoint("BOTTOMRIGHT", V.stage, "TOPLEFT", q[3], -q[4])
            lid:SetAlpha(dark)
            lid:Show()
        else
            lid:Hide()
        end
    end
    local cr, cg, cb = 0.47, 1, 0.75
    if not hearth then cr, cg, cb = 0.75, 0.51, 1 end
    for i = 0, 25 do
        local q = Rnd(i) * 6.283 + u * (3 + Rnd(i + 5) * 4)
        local v = (16 + Rnd(i + 7) * 70) * (1.1 - o * 0.7)
        local t = Take(V.motes)
        t:SetTexture(C.TEX_DOT)
        local s = (1.6 + Rnd(i + 9) * 2.6) * 4
        Box(t, V.motes.f, x + cos(q) * v, y + sin(q) * v * 0.55 - o * Rnd(i + 3) * 46, s, s)
        t:SetVertexColor(cr, cg, cb, 0.65 * o)
    end
    V.white = max(V.white, 1 - abs(f - 0.5) * 14)
    V.whiteCol = hearth and "#c9ffe6" or "#ead6ff"
    Card(hearth and "HEARTHSTONE" or "TELEPORTED", trip)
end

---------------------------------------------------------------------------
-- Statistics, names
---------------------------------------------------------------------------

local function Clock(s)
    s = max(0, floor(s + 0.5))
    if s >= 3600 then return ("%dh %02dm"):format(floor(s / 3600), floor(s % 3600 / 60)) end
    return ("%d:%02d"):format(floor(s / 60), s % 60)
end
local function Miles(y) return ("%.1f miles"):format(y / 1760) end
H.Clock = Clock

local function Pin(kind, x, y, s, a)
    local t = Take(V.marks)
    if kind == "kill" then
        t:SetTexture(C.TEX_BLADES)
    else
        t:SetTexture(C.TEX_SKULL)
    end
    t:SetVertexColor(1, 1, 1, a or 1)
    Box(t, V.marks.f, x, y, s, s)
end

local function Stats(S, u, t, e0, f, fx)
    local x, y = 14, 14 + 33 * Ease(f)
    local life
    for i = D.V.evN, 1, -1 do
        if S.ev[i].kind ~= "kill" then life = S.ev[i] break end
    end
    local walked, rode = Plan.Gone(S, t)
    local rows = { { "This life", Clock(t - (life and life.t or S.st[1].p[1][3])) },
        { "On foot", Miles(walked) }, { "By air or sea", Miles(rode) } }
    Place(V.stats, x, y, 196, 106 + #rows * 20)
    local k, d, run = e0 and e0.k or 0, e0 and e0.d or 0, e0 and e0.run or 0
    Say(tostring(k), x + 50, y + 42, 34, "#ffd100", 1, Bump(k, "slain", u, fx))
    Say("slain", x + 50, y + 60, 13, "#d9c79d", 1)
    Say(tostring(d), x + 146, y + 42, 34, "#ff6a5c", 1, Bump(d, "fallen", u, fx))
    Say("fallen", x + 146, y + 60, 13, "#d9c79d", 1)
    for i = 0, 7 do
        local lit = i < run
        Pin("kill", x + 21 + i * 22, y + 82, lit and 15 or 12, lit and 1 or 0.28)
    end
    for i, r in ipairs(rows) do
        Say(r[1], x + 12, y + 112 + (i - 1) * 20, 14, "#d9c79d", 1, 1, "l")
        Say(r[2], x + 184, y + 112 + (i - 1) * 20, 14, "#ffffff", 1, 1, "r")
    end
end

local ROWS = 8

-- Fit a name into width w at size px, shortening it with an ellipsis.
local function Fit(s, px, w)
    if Width(s, px) <= w then return s end
    local out = s
    while #out > 3 and Width(out .. MORE, px) > w do
        out = out:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    end
    return out .. MORE
end

local function Roll(S, u, f, fx)
    if V.namesAt ~= D.V.evN then
        V.names, V.namesAt = Plan.Names(S, u), D.V.evN
        V.fit = {}
    end
    local l = V.names
    if #l == 0 then V.roll:Hide() return end
    local w = 212
    local x, y = W - w - 14, 14 + 33 * Ease(f)
    local more, n = #l - ROWS, min(#l, ROWS)
    Place(V.roll, x, y, w, 38 + n * 23 + (more > 0 and 22 or 0))
    Pin("kill", x + w - 62, y + 17, 12)
    Pin("death", x + w - 24, y + 16, 13)
    Say("Names", x + 12, y + 22, 15, "#ffd100", 1, 1, "l")
    local grow = Ease((u - l[1].u) / 0.35)
    for i = 1, n do
        local v = l[i]
        local q, a = y + 46 + (i - 1) * 23, u - v.u
        local hot = (i == 1 and fx) and 1 + 0.5 * exp(-a * 6) or 1
        local alpha = i == 1 and grow or 1
        if i == 1 then
            local t = Take(V.rows)
            t:SetColorTexture(1, 0.745, 0.235, 0.34 * exp(-a * 1.4))
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", V.stage, "TOPLEFT", x + 3, -(q - 16))
            t:SetSize(w - 6, 22)
        end
        V.fit[v] = V.fit[v] or Fit(v.n, 15, w - 92)
        Say(V.fit[v], x + 12, q, 15, v.unnamed and "#cfc6b4" or ClassHex(v.c), alpha, hot, "l")
        if v.k > 0 then Say(tostring(v.k), x + w - 62, q, 15, "#ffd100", alpha, v.k > 1 and hot or 1) end
        if v.d > 0 then Say(tostring(v.d), x + w - 24, q, 15, "#ff6a5c", alpha) end
    end
    if more > 0 then Say(("and %d more"):format(more), x + 12, y + 44 + n * 23 + 2, 14, "#d9c79d", 1, 1, "l") end
end

-- The end: the totals, the best streak, the top rival, the whole roll.
local function End(S, a, SH)
    V.dark = max(V.dark, Ease(a * 3) * 0.74)
    local L = S.ev[#S.ev]
    local title = S.stay and (Name(S.stay) .. ", " .. S.src.day) or S.src.title
    Slam(title, W / 2, SH / 2 - 50, 36, "#ffd100", a - 0.15, 99, MORPH)
    if not L then return end
    Slam(L.k .. " slain", W / 2 - 130, SH / 2 + 14, 42, "#ffd100", a - 0.45, 99)
    Slam(L.d .. " fallen", W / 2 + 130, SH / 2 + 14, 42, "#ff6a5c", a - 0.65, 99)
    local rival
    for _, e in ipairs(S.ev) do
        if e.n and (e.vk or 0) + (e.vd or 0) > 1 then rival = e end
    end
    local bits = {}
    if (S.best or 0) > 1 then bits[#bits + 1] = "Best streak " .. S.best end
    if rival then bits[#bits + 1] = ("%s %d to %d"):format(rival.n, rival.vk or 0, rival.vd or 0) end
    local walked = Plan.Gone(S, 1e12)
    bits[#bits + 1] = Miles(walked) .. " on foot"
    Slam(table.concat(bits, DOT), W / 2, SH / 2 + 66, 20, "#efe2c2", a - 0.9, 99)
    local all = {}
    for _, v in ipairs(Plan.Names(S, 1e12)) do
        if v.k > 0 and not v.unnamed then all[#all + 1] = v end
    end
    table.sort(all, function(p, q) if p.k ~= q.k then return p.k > q.k end return p.n < q.n end)
    local s = {}
    for i = 1, min(12, #all) do s[i] = all[i].n .. (all[i].k > 1 and (" " .. TIMES .. all[i].k) or "") end
    local lines = { table.concat(s, DOT, 1, min(6, #s)), #s > 6 and table.concat(s, DOT, 7, #s) or "" }
    if #all > 12 then lines[2] = lines[2] .. DOT .. ("and %d more"):format(#all - 12) end
    for i, text in ipairs(lines) do Slam(text, W / 2, SH / 2 + 112 + (i - 1) * 28, 17, "#d9c79d", a - 1.2, 99) end
end

---------------------------------------------------------------------------
-- A tick
---------------------------------------------------------------------------

-- o: what ReplayDraw.Frame returned. f: how much of a fight the shot is.
-- show: how much of all this shows (it goes as the replay hands back to
-- the real map).
function H.Frame(S, u, o, f, stay, show)
    show = show or 1
    if V.shown ~= show then
        for _, l in ipairs(V.layers) do l:SetAlpha(show) end
        V.shown = show
    end
    local SH, fx = D.V.SH, o.fx
    local me, e0, age = o.me, o.e0, o.age
    V.k, V.white, V.dark = o.k, 0, 0
    -- colour drains when you die, and comes back when you do
    local drain = o.drain
    V.veil:SetColorTexture(0.043, 0.051, 0.071, drain * 0.22)
    local vig = 1 - (1 - drain * 0.75) * (1 - (fx and f * 0.45 or 0))
    V.vig:SetVertexColor(0, 0, 0, vig)
    local heat = o.heat
    if heat >= 3 and drain <= 0 then
        V.hot:SetVertexColor(0.745, 0.275, 0, 0.16 + 0.07 * min(4, heat - 2) + 0.05 * sin(u * 5))
        V.hot:Show()
    else
        V.hot:Hide()
    end
    V.eye:Hide()
    for _, lid in ipairs(V.lids) do lid:Hide() end
    -- the letterbox of a fight
    local bh = 44 * Ease(f)
    if bh > 0.5 then
        V.top:ClearAllPoints()
        V.top:SetPoint("TOPLEFT", V.stage, "TOPLEFT", 0, 0)
        V.top:SetSize(W, bh)
        V.bottom:ClearAllPoints()
        V.bottom:SetPoint("BOTTOMLEFT", V.stage, "TOPLEFT", 0, -SH)
        V.bottom:SetSize(W, bh)
        V.top:Show() V.bottom:Show()
    else
        V.top:Hide() V.bottom:Hide()
    end
    Trip(me, u, o.X0, o.Y0, SH)
    if e0 then Tell(e0, age, SH) end
    -- the zone's name as you arrive (following only)
    local m = o.map
    local zu = u - m.u
    if not stay and zu >= 0 and zu < 2 and u < S.over and (not e0 or age > 1.8) and (not me.h or me.h.kind == "spirit") then
        Say(Name(m.z), W / 2, 92, 40, "#ffd100", Ease(zu * 4) * Ease((2 - zu) * 2), 1, "c")
    end
    V.pool = V.pwords
    Stats(S, u, me.t, e0, f, fx)
    Roll(S, u, f, fx)
    V.pool = V.words
    local a = u - S.over
    if a > 0 then End(S, a, SH) end
    -- flashes: a kill's white, a death's red, the light of a jump, the end's dark
    local fr, fg, fb, fa = 0, 0, 0, 0
    if fx and e0 then
        local c = e0.kind == "death" and "#b3120c" or "#fff4d0"
        fa = ({ kill = 0.85, death = 0.9, fall = 0.5 })[e0.kind] - age * (e0.kind == "kill" and 9 or 5)
        fr, fg, fb = Hex(c)
    end
    if V.white > 0 and V.white > fa then fr, fg, fb = Hex(V.whiteCol) fa = V.white end
    V.flash:SetColorTexture(fr, fg, fb, C01(fa))
    -- the end's dark covers the panels too, under its own words
    V.endVeil:SetColorTexture(0.031, 0.02, 0.012, C01(V.dark))
    Done(V.motes) Done(V.bands) Done(V.marks) Done(V.rows) Done(V.pwords) Done(V.words)
end

function H.Reset()
    V.seen, V.names, V.namesAt = {}, nil, nil
end

function H.Clear()
    for _, p in ipairs({ V.motes, V.bands, V.marks, V.rows, V.pwords, V.words }) do
        if p then p.n = 0 Done(p) end
    end
    if V.stats then V.stats:Hide() V.roll:Hide() end
end
