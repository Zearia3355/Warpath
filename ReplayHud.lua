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

H.NewWord = NewWord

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
    w:SetPoint("CENTER", V.on or V.stage, "TOPLEFT", x / k, -(y - size * 0.34) / k)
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

H.Width = Width

-- Words that land: big, then settle with a small bounce. The opening size
-- is capped so a long name still fits the width. Optional driftY floats
-- upward like WoW scrolling combat text.
local function Slam(s, x, y, size, color, a, dur, face, flags, driftY)
    if not s or s == "" or a < 0 or a > dur then return end
    local from = Clamp(W * 0.96 / max(1, Width(s, size, face)), 1, 2.35)
    local k = a < 0.12 and Mix(from, 0.94, (a / 0.12) ^ 2) or a < 0.20 and Mix(0.94, 1, (a - 0.12) / 0.08) or 1
    local dy = driftY and driftY ~= 0 and (driftY * Ease(C01(a / max(0.05, dur)))) or 0
    Say(s, x, y + dy, size, color, C01(a / 0.05) * Ease((dur - a) * 4.5), k, "c", face, flags)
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
    V.motes = Pool(veil, "tex", "OVERLAY", 0, "ADD")
    V.flash = veil:CreateTexture(nil, "OVERLAY", nil, 2)
    V.flash:SetAllPoints(veil)
    local bars = Layer(21)
    V.top = bars:CreateTexture(nil, "ARTWORK")
    V.bottom = bars:CreateTexture(nil, "ARTWORK")
    for _, t in ipairs({ V.top, V.bottom }) do t:SetColorTexture(0.031, 0.024, 0.016, 1) end
    -- a jump's pictures, over the light so it never washes them out
    V.rims = Pool(bars, "tex", "OVERLAY", 1)
    V.stones = Pool(bars, "tex", "OVERLAY", 2)
    V.crests = Pool(bars, "face")
    V.crests.make = function(on)
        local t = on:CreateTexture(nil, "OVERLAY", nil, 2)
        t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
        t.round = on:CreateMaskTexture()
        t.round:SetTexture(C.TEX_STEP, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        t:AddMaskTexture(t.round)
        return t
    end
    local words = Layer(22)
    V.bands = Pool(words, "tex", "BACKGROUND")
    -- the panels, their marks and words; the end's dark over them; then
    -- the words that land, over everything
    local panels = Layer(23)
    V.stats, V.roll = Panel(panels), Panel(panels)
    V.bosses = Panel(panels) -- a run's bosses, beside the door (art director: a plate so they read over any map)
    V.pileLayer = panels
    V.pileBtns = {}
    -- a gear or roll moment: the game's loot-won toast; up to three stack
    -- (3.10, concept G), newest on top
    V.toasts = { Panel(panels), Panel(panels), Panel(panels) }
    V.toast = V.toasts[1]
    V.bubble = Panel(panels) -- what the Spirit Healer says, pale like the game's own bubbles
    V.bubble:SetBackdropColor(0.02, 0.02, 0.03, 0.88)
    V.bubble:SetBackdropBorderColor(0.86, 0.90, 0.96, 0.95)
    -- a moment's art (Joe, round 2: a dungeon's emblem, the field's, a quest's
    -- "?", the loot toast's icon): glow under, plate, emblem, light over
    local moments = Layer(24)
    V.mGlow = Pool(moments, "tex", "BACKGROUND", 0, "ADD")
    V.mBack = Pool(moments, "tex", "BORDER", 0)
    V.mArt = Pool(moments, "tex", "ARTWORK", 0)
    V.mTop = Pool(moments, "tex", "ARTWORK", 2)
    V.mShine = Pool(moments, "tex", "OVERLAY", 0, "ADD")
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
    V.saveLayer = wordFrames
    V.measure = wordFrames:CreateFontString(nil, "OVERLAY")
    V.measure:SetFont(FRIZ, 14, "THICKOUTLINE")
    V.measure:SetAlpha(0)
end

---------------------------------------------------------------------------
-- What the words say
---------------------------------------------------------------------------

local ORD = { "Once", "Twice", "Three times", "Four times" }
local function Ord(n) return ORD[n] or (n .. " times") end
local FALL_HEAD = { "GRAVITY WINS", "A LONG WAY DOWN", "GRAVITY WINS, THREE NIL" }
local FALL_SUB = { "The ground never even moved.", "Gravity remains undefeated.", "Still undefeated." }
local STREAK_NAME = { [3] = "BLOODTHIRSTY", [5] = "RAMPAGE", [7] = "UNRELENTING", [10] = "WARMONGER", [15] = "UNSTOPPABLE", [20] = "LEGEND" }
local MK_NAME = { [2] = "DOUBLE KILL", [3] = "TRIPLE KILL", [4] = "QUAD KILL" }
local MID = "  \194\183  "

-- Dry sarcastic PvE death lines on the same Classic Bottom aesthetic.
local function ComedicPvE(e)
    local cause = tostring(e.cause or ""):lower()
    if e.how == "fall" or e.fell then
        local idx = Clamp(e.nth or 1, 1, 3)
        return FALL_HEAD[idx], e.pl or "", FALL_SUB[idx] .. " Not counted.", "GRAVITY 1 \194\183 YOU 0"
    end
    if e.how == "drown" then
        return "FORGOT TO BREATHE", e.pl or "", "Water: 1 \194\183 Lungs: 0. Not counted.", "DROWNED!"
    end
    if e.how == "fatigue" then
        return "SWAM TOO FAR", e.pl or "", "The ocean kept you. Not counted.", "EXHAUSTED!"
    end
    local rank = e.ccl == "elite" and " Elite" or ""
    local bits = {}
    if type(e.clv) == "number" and e.clv > 0 then bits[#bits + 1] = "Level " .. e.clv .. rank end
    if e.cause and e.cause ~= "" then bits[#bits + 1] = tostring(e.cause) end
    if e.pl and e.pl ~= "" then bits[#bits + 1] = "(" .. e.pl .. ")" end
    local desc = table.concat(bits, " ")
    if cause:find("weed", 1, true) or cause:find("lasher", 1, true) or cause:find("vine", 1, true) then
        return "DEFEATED BY A PLANT", desc, "A salad won. Not counted.", "BOTANY WINS!"
    end
    if cause:find("mosh", 1, true) or cause:find("ogre", 1, true) or cause:find("brute", 1, true) then
        if e.ccl == "elite" then return "BIT OFF TOO MUCH", desc, "Bold choice. Not counted.", "ELITE WIPE!" end
        return "OUTSMARTED BY AN OGRE", desc, "Mercifully not counted.", "NOT A PLAYER!"
    end
    if cause:find("brinescale", 1, true) or cause:find("murloc", 1, true) then
        return "MURLOC VICTIM", desc, "Mrglgrlgrl. Not counted.", "MRGLGRL!"
    end
    if cause:find("spider", 1, true) or cause:find("creeper", 1, true) then
        return "WRAPPED UP", desc, "No enemy player. Not counted.", "BUG SQUASHED YOU!"
    end
    if e.ccl == "elite" then
        return "AMBITION EXCEEDED ARMOR", desc, "No enemy player. Not counted.", "ELITE WIPE!"
    end
    local head = (e.cause and e.cause ~= "") and ("HUMBLED BY " .. tostring(e.cause):upper()) or "THE WILDS CLAIM YOU"
    local sub = (e.pveNth or 0) > 1 and ("PvE Death #" .. e.pveNth .. ". Still not a player.") or "No enemy player. Not counted."
    return head, desc, sub, "NOT COUNTED"
end

-- the game's class colour on the dark map: the book's one class-colour rule
-- (Book.GameColor, style guide 1c)
local function ClassHex(c)
    local r, g, b
    if ns.Book then r, g, b = ns.Book.GameColor(c) end
    if not r then return "#ffffff" end
    return ("#%02x%02x%02x"):format(floor(r * 255 + 0.5), floor(g * 255 + 0.5), floor(b * 255 + 0.5))
end

-- Who a foe was, from what the campaign kept when they fell or killed you:
-- "Level 32 Night Elf Priest <Guild>", or "" when nothing was seen.
local function Who(e)
    local lv = type(e.lv) == "number" and e.lv ~= 0 and e.lv or nil
    local d = ns.Foes and ns.Foes.Describe and ns.Foes.Describe(lv, e.ra, e.c, e.gu) or ""
    if d == "" then return "" end
    return (lv and "Level " or "") .. d
end
H.Who = Who

-- The score with one foe, after this event (vk, vd: your kills of them,
-- theirs of you).
local function Score(e)
    local k, d = e.vk or 0, e.vd or 0
    if k > d then return ("You lead %d to %d"):format(k, d) end
    if k == d then return ("All square, %d to %d"):format(k, d) end
    return ("They lead %d to %d"):format(d, k)
end

-- What fight e says: its title, who it was, a line under them, the shouts on
-- the map and the streak on top, and how long they stand (ReplayRead.lua
-- counts their words).
local function Lines(e)
    local dur, bandCol, title, titleCol, who, sub, subCol = 1.75, "#3d0d08", "", "#ffffff", "", "", "#ffd98a"
    local crits, streakCrit = {}, nil
    if e.kind == "fall" then
        local head, desc, psub, crit = ComedicPvE(e)
        dur, bandCol, title, titleCol, who, sub, subCol = 2.30, "#2b2620", head, "#ebe2cc", desc, psub, "#cfc4aa"
        crits[1] = { t = crit, col = "#dcd0b4", sz = 28 }
    elseif e.kind == "kill" then
        local again = (e.vk or 0) > 1
        local run = e.run or 0
        local isGrudge = e.tag == "grudge" or e.ft == "grudge"
        dur = e.beat == "streak" and 2.05 or 1.75
        bandCol = isGrudge and "#6b2b06" or again and "#6d1208" or run >= 5 and "#7a3f06" or "#3d0d08"
        title = (e.n or "An enemy"):upper() .. (again and " AGAIN" or " FALLS")
        titleCol = ClassHex(e.c)
        who = e.n and Who(e) or ""
        local bits = {}
        if e.payback then bits[#bits + 1] = Score(e)
        elseif again then bits[#bits + 1] = Ord(e.vk) .. " tonight"
        elseif e.tag == "first" then bits[#bits + 1] = "First blood on this player" end
        if e.av then bits[#bits + 1] = "Avenged in " .. floor(e.av + 0.5) .. "s"
        elseif e.ft == "rezkill" then bits[#bits + 1] = "Right off the rez" end
        if e.dur and e.dur >= 25 then bits[#bits + 1] = floor(e.dur + 0.5) .. "s duel" end
        sub = table.concat(bits, MID, 1, min(2, #bits))

        if (e.mk or 0) >= 2 then crits[#crits + 1] = { t = (MK_NAME[e.mk] or ("BLOODBATH " .. TIMES .. e.mk)) .. "!", col = "#ffd100", sz = 34 } end
        if isGrudge then crits[#crits + 1] = { t = "GRUDGE SETTLED!", col = "#ff9a1f", sz = 32 }
        elseif e.tag == "avenged" then crits[#crits + 1] = { t = "AVENGED!", col = "#ffd100", sz = 30 }
        elseif e.payback then crits[#crits + 1] = { t = "PAYBACK!", col = "#ffae33", sz = 30 } end
        if e.ft == "clutch" and e.hp then crits[#crits + 1] = { t = "CLUTCH " .. e.hp .. "% HP!", col = "#ff6e66", sz = 30 } end
        if type(e.odds) == "table" and (e.odds[1] or 0) > (e.odds[2] or 1) then
            crits[#crits + 1] = { t = (e.odds[2] or 1) .. "v" .. e.odds[1] .. " CLUTCH!", col = "#7ee0ff", sz = 29 }
        end
        if e.ft == "underdog" or (e.lvDiff and e.lvDiff >= 3) then
            crits[#crits + 1] = { t = "UNDERDOG +" .. (e.lvDiff or 3) .. "!", col = "#dda6ff", sz = 28 }
        end
        if run > 1 then
            local stName = STREAK_NAME[run] and (" \194\183 " .. STREAK_NAME[run]) or ""
            streakCrit = { t = run .. " IN A ROW" .. stName, col = run >= 5 and "#ff8c1a" or "#ffd100", sz = min(44, 30 + run * 2.5) }
        end
    else
        local back = e.n and (e.vk or 0) > 0
        local againD = e.n and (e.vd or 0) > 1
        dur = e.beat == "streakEnd" and 2.45 or 2.15
        bandCol, titleCol, subCol = "#080505", "#ff4a3a", "#ffb3a8"
        title = back and (e.n:upper() .. " STRIKES BACK") or againD and (e.n:upper() .. " AGAIN")
            or e.n and (e.n:upper() .. " ENDS YOU") or "YOU FALL"
        who = e.n and Who(e) or ""
        local bits = {}
        if back then bits[#bits + 1] = Score(e)
        elseif againD then bits[#bits + 1] = Ord(e.vd) .. " tonight" end
        if (e.ended or 0) > 2 then bits[#bits + 1] = "Your streak of " .. e.ended .. " is over" end
        if e.trade then bits[#bits + 1] = "Took " .. e.trade .. " down with you" end
        if e.pl and e.pl ~= "" then bits[#bits + 1] = e.pl end
        sub = table.concat(bits, MID, 1, min(2, #bits))

        if (e.ended or 0) >= 3 then crits[#crits + 1] = { t = e.ended .. "-STREAK BROKEN!", col = "#ff5c4d", sz = 34 } end
        if e.camped then crits[#crits + 1] = { t = "CAMPED!", col = "#ff4a3a", sz = 32 } end
        if e.trade then crits[#crits + 1] = { t = "MUTUAL TRADE!", col = "#ffd100", sz = 30 } end
        if e.lvDiff and e.lvDiff >= 8 then crits[#crits + 1] = { t = "+" .. e.lvDiff .. " LVL GANK!", col = "#ffbe66", sz = 29 } end
        if e.guildRetal == "death" and e.gu then crits[#crits + 1] = { t = "<" .. e.gu .. "> REVENGE!", col = "#ff9e94", sz = 26 } end
    end

    return { dur = dur, band = bandCol, title = title, titleCol = titleCol, who = who, sub = sub, subCol = subCol, crits = crits, streak = streakCrit }
end
H.Lines = Lines

local function Tell(e, a, SH, sx, sy)
    if a < 0 or a > 2.5 then return end -- (none stands longer)
    local l = Lines(e)
    local dur, bandCol, title, titleCol, who, sub, subCol = l.dur, l.band, l.title, l.titleCol, l.who, l.sub, l.subCol
    local crits, streakCrit = l.crits, l.streak
    if a > dur then return end
    -- 1. Unified Classic Bottom torn-band
    local y = (who ~= "" and sub ~= "") and (SH - 136) or (SH - 114)
    Band(y - 42, 60, bandCol, a, dur)
    Slam(title, W / 2, y + 2, 42, titleCol, a, dur, nil, "THICKOUTLINE")
    if who ~= "" then Slam(who, W / 2, y + 34, 19, e.kind == "fall" and "#d9ceb4" or ClassHex(e.c), a - 0.14, dur - 0.08) end
    if sub ~= "" then Slam(sub, W / 2, y + (who ~= "" and 58 or 34), 19, subCol, a - 0.16, dur - 0.16) end

    -- 2. Style B: Top Streak headline + On-Map Crit Pops bursting off the combat pin
    if streakCrit then
        Slam(streakCrit.t, W / 2, 102, streakCrit.sz, streakCrit.col, a - 0.16, dur - 0.16, nil, "THICKOUTLINE", -10)
    end
    if #crits > 0 then
        local fx = Clamp(sx or (W / 2), 235, W - 235)
        local fy = Clamp((sy or (SH / 2)) - 34, 152, SH - 198)
        for idx = 1, min(2, #crits) do
            local c = crits[idx]
            local ox = idx == 1 and 0 or ((sx or W / 2) > W / 2 and -34 or 34)
            local oy = idx == 1 and 0 or -40
            Slam(c.t, fx + ox, fy + oy, min(31, c.sz - 1), c.col, a - (0.06 + (idx - 1) * 0.12), dur - 0.10, nil, "THICKOUTLINE", -38)
        end
    end
end

local function Span(s)
    if s < 5400 then return floor(s / 60 + 0.5) .. " minutes" end
    return (("%.1f"):format(s / 3600):gsub("%.0$", "")) .. " hours"
end

H.Span = Span
local function Name(z) return ns.MapName(z) end

-- How you got there: a card at the foot, and for a jump an eye of light
-- that closes on you and opens somewhere else.
-- A teleport or a hearth (Joe, 2026-12-22): light gathers on you, goes over the
-- map as one streak, and comes down where you land, which gets most of the
-- time. Its words are ReplayVoice's.
local function Jump(me, u, X, Y)
    local h, a, J = me.h, u - me.h.u0, Plan.JUMP
    local tr, tg, tb = 0.75, 0.51, 1
    if h.kind == "hearth" then tr, tg, tb = 0.47, 1, 0.75 end
    local function Light(tex, px, py, w, hh, al, white)
        local t = Take(V.motes)
        t:SetTexture(tex)
        Box(t, V.motes.f, px, py, w, hh)
        white = white or 0
        t:SetVertexColor(Mix(tr, 1, white), Mix(tg, 1, white), Mix(tb, 1, white), al)
    end
    local function Dot(px, py, s, al) Light(C.TEX_DOT, px, py, s, s, al) end
    local function Ring(px, py, s, al) Light(ART .. "ring", px, py, s, s, al) end
    local function At(g)
        return X + Mix(h.A[1], h.B[1], g) * V.k, Y + (Mix(h.A[2], h.B[2], g) - Plan.Arc(h, g)) * V.k
    end
    local ax, ay = At(0)
    local bx, by = At(1)
    -- leaving: light rises off you, and a ring runs out as you go
    if a < 0.75 then
        local o = Ease(a / 0.3) * Ease((0.75 - a) / 0.3)
        for i = 0, 21 do
            local q = (Rnd(i) + u * (0.7 + Rnd(i + 5))) % 1
            Dot(ax + (Rnd(i + 7) - 0.5) * 44 * (1 - q * 0.5), ay + 10 - q * 74, 5 + Rnd(i + 9) * 7, o * (1 - q) * 0.9)
        end
        Dot(ax, ay, 95 * o, 0.5 * o)
    end
    local q0 = (a - 0.36) / 0.6
    if q0 > 0 and q0 < 1 then Ring(ax, ay, 20 + 150 * (1 - (1 - q0) ^ 3), (1 - q0) * 0.95) end
    -- on the way: the tail thins out behind, and is gone soon after you land
    local g, b = me.fly, a - J.land + 0.08
    local tail = Ease((0.5 - b) / 0.35)
    if g > 0 and tail > 0 then
        for i = 0, 70 do
            local q = g - i * 0.0075
            if q > 0 and q < 1 then
                local tx, ty = At(q)
                local w = 1 - i / 71
                Dot(tx, ty, 4 + 15 * w * w, 0.85 * w * tail)
            end
        end
        if g < 1 then
            local x, y = At(g)
            Dot(x, y, 58, 0.8)
            Dot(x, y, 26, 1)
        end
    end
    if b <= 0 then return end
    -- the arrival: a column of light comes down on the spot, rings run out
    -- from it, and sparks fly up and settle
    local o, tall = Ease((1.25 - b) / 0.8), 300 * Ease(b / 0.16)
    if o > 0 then
        for i, wide in ipairs({ 120, 40 }) do
            Light(ART .. "beam", bx, by - tall / 2, wide * (1 + 0.25 * (1 - o)), tall, 0.75 * o, i * 0.25)
        end
    end
    Dot(bx, by, 60 + 170 * Ease(b / 0.12), 0.9 * Ease((0.55 - b) / 0.45))
    for i = 0, 2 do
        local q = (b - 0.05 - i * 0.17) / 0.95
        if q > 0 and q < 1 then Ring(bx, by, 24 + (250 - i * 45) * (1 - (1 - q) ^ 3), (1 - q) * (1 - i * 0.2)) end
    end
    for i = 0, 25 do
        local q = b / (0.7 + Rnd(i + 11) * 0.8)
        if q < 1 then
            local w, far = Rnd(i) * 6.283, (30 + Rnd(i + 5) * 85) * (1 - (1 - q) ^ 2)
            Dot(bx + cos(w) * far, by + sin(w) * far * 0.6 - sin(q * 3.14159) * 34, 5 + Rnd(i + 9) * 7, (1 - q) * 0.95)
        end
    end
end

-- A little picture over the spot you leave and the spot you land on, in the
-- game's own icons: a portal and the crest of the city it opened on, or your
-- hearthstone. They stand on the ground and only fade, and make way for the
-- next fight and for a quest's words. (The city's own portal icons were
-- "green-blue tinted and not recognizable": Joe, 2026-12-22.)
local ICON, STONE = "Interface\\Icons\\", "Interface\\Minimap\\Tracking\\Innkeeper"
local PORTAL, GLADE = ICON .. "INV_Enchant_VoidSphere", ICON .. "Spell_Arcane_TeleportMoonglade"
local CREST = { [1458] = "Scourge", [1456] = "Tauren", [1454] = "Orc", [1453] = "Human", [1455] = "Dwarf", [1457] = "Nightelf" }
local function Pictures(S, u, X, Y)
    for _, h in ipairs(S.hops) do
        if Plan.Jump(h) and u >= h.u0 and u < h.u1 + 0.8 then
            local land, stop = h.u0 + Plan.JUMP.land, h.u1 + 0.8
            for _, e in ipairs(S.ev) do if e.u > h.u1 then stop = max(h.u1, min(stop, e.u - 0.5)) break end end
            for _, d in ipairs(S.deeds) do
                if d.kind == "quest" and d.u > h.u1 - 0.3 then stop = max(h.u1, min(stop, d.u + 0.1)) break end
            end
            local there = u >= land
            local a, to = u - (there and land or h.u0), there and stop or land
            local P, tex, size = h.A, h.kind == "hearth" and STONE or PORTAL, 58
            if there then
                P, size = h.B, 78
                if CREST[h.to] then tex = ICON .. "INV_Misc_Tournaments_Banner_" .. CREST[h.to]
                elseif h.to == 1450 and h.kind ~= "hearth" then tex = GLADE end
            end
            local k
            if there then -- comes down with the light
                k = a < 0.16 and Mix(2.6, 0.9, (a / 0.16) ^ 2) or a < 0.28 and Mix(0.9, 1, (a - 0.16) / 0.12) or 1
            else
                k = a < 0.14 and Mix(0.2, 1.15, a / 0.14) or a < 0.24 and Mix(1.15, 1, (a - 0.14) / 0.1) or 1
            end
            local stone = tex == STONE
            if stone then size = there and 84 or 72 end
            local x, y = X + P[1] * V.k, Y + P[2] * V.k - size / 2 - 20
            local al = C01(a / 0.08) * Ease((to - u) * 2.5)
            if al > 0.004 then
                local t = Take(stone and V.stones or V.crests)
                if not stone then -- a thin gold rim on a dark edge, so it reads over any map
                    for n = 1, 2 do
                        local r = Take(V.rims)
                        r:SetTexture(C.TEX_STEP)
                        local d = size * k + (n == 1 and 9 or 5)
                        Box(r, V.rims.f, x, y, d, d)
                        if n == 1 then r:SetVertexColor(0.08, 0.05, 0.02, al) else r:SetVertexColor(0.93, 0.74, 0.32, al) end
                    end
                    Box(t.round, V.crests.f, x, y, size * k, size * k)
                end
                t:SetTexture(tex)
                Box(t, V.crests.f, x, y, size * k, size * k)
                t:SetVertexColor(1, 1, 1, al)
            end
        end
    end
end

-- A message that lands as one piece, like a crit: every line grows and settles
-- about the middle of the whole. Then it hangs there, drifting a little, and
-- goes as slowly as smoke.
local function Together(l, a, dur)
    local wide = 1
    for _, q in ipairs(l.lines) do wide = max(wide, Width(q[1], q[2])) end
    local from = Clamp(W * 0.8 / wide, 1, 2.1)
    local k = a < 0.12 and Mix(from, 0.94, (a / 0.12) ^ 2) or a < 0.20 and Mix(0.94, 1, (a - 0.12) / 0.08) or 1
    local y, al = l.y + 7 - 14 * C01(a / dur), C01(a / 0.05) * Ease((dur - a) / 0.6)
    for _, q in ipairs(l.lines) do Say(q[1], l.x, y + q[4] * k + q[2] * 0.34 * (1 - k), q[2], q[3], al, k, "c", nil, "THICKOUTLINE") end
end

-- What ReplayVoice says at u: its messages where it stood them, a zone's name
-- and the last fights at the top.
local function Speak(S, u)
    for _, l in ipairs(S.lines or {}) do
        local a, dur = u - l.u0, l.u1 - l.u0
        if a < 0 then break end
        if a < dur then
            if l.lines then Together(l, a, dur)
            elseif l.lane == "form" then
                Slam(l.big, W / 2, 84, 24, "#efe2c2", a, dur, nil, "THICKOUTLINE")
                local n = #l.form
                for i = 1, 5 do
                    local won = l.form[n - 5 + i]
                    Slam(won and "WIN" or "LOSS", W / 2 + (i - 3) * 104, 124, 29, won and "#ffd100" or "#ff6a5c", a - 0.12 * i, dur - 0.12 * i, nil, "THICKOUTLINE")
                end
            else
                local size = floor(42 * min(1, 548 / max(1, Width(l.big, 42)))) -- between the count and the names
                Slam(l.big, W / 2, 92, size, "#ffd100", a, dur, nil, "THICKOUTLINE")
                Slam(l.small, W / 2, 126, 20, "#efe2c2", a, dur, nil, "THICKOUTLINE")
                Slam(l.wit, W / 2, 164, 28, "#fff8e6", a, dur, nil, "THICKOUTLINE")
            end
        end
    end
end

-- A deed while the clock stands for it (3.9.0): a card at the foot, as a
-- trip's is, and for a dungeon run its bosses beside the door, one by one.
local SLOT = { [1] = "head", [2] = "neck", [3] = "shoulders", [5] = "chest", [6] = "waist", [7] = "legs",
    [8] = "feet", [9] = "wrists", [10] = "hands", [11] = "ring", [12] = "ring", [13] = "trinket", [14] = "trinket",
    [15] = "back", [16] = "main hand", [17] = "off hand", [18] = "ranged" }
local function HM(s) s = max(0, floor(s / 60 + 0.5)) return ("%d:%02d"):format(floor(s / 60), s % 60) end
local QUALITY = Plan.QUALITY
local function LinkHex(link)
    local q = Plan.ItemQuality(nil, link)
    if q and QUALITY[q] then return QUALITY[q] end
    local c = type(link) == "string" and link:match("|c%x%x(%x%x%x%x%x%x)")
    return c and ("#" .. c:lower()) or "#ffd100"
end
local function Joined(bits) return table.concat(bits, DOT) end
H.HM, H.LinkHex = HM, LinkHex

-- The card's two lines for a deed: big, its colour, small.
function H.DeedWords(e)
    local bits = {}
    if e.kind == "run" then
        bits[1] = Span(max(60, e.stop - e.t)) .. " inside"
        local n = #e.bosses > 0 and #e.bosses or e.count or 0
        if n > 0 then bits[#bits + 1] = n == 1 and "1 boss" or (n .. " bosses") end
        local last = e.bosses[#e.bosses] and e.bosses[#e.bosses].n or e.last
        if last then bits[#bits + 1] = last .. " slain" end
        if (e.deaths or 0) > 0 then bits[#bits + 1] = e.deaths == 1 and "1 fall" or (e.deaths .. " falls") end
        return (e.n or "A dungeon"):upper(), "#ffd100", Joined(bits)
    elseif e.kind == "bg" then
        local sc = type(e.score) == "table" and e.score[1] and e.score[2] and (" " .. e.score[1] .. " to " .. e.score[2]) or ""
        bits[1] = e.res == "won" and ("Won" .. sc) or e.res == "lost" and ("Lost" .. sc) or "Left early"
        if (e.len or 0) > 0 then bits[#bits + 1] = Span(max(60, e.len)) end
        if (e.honor or 0) > 0 then bits[#bits + 1] = floor(e.honor + 0.5) .. " honour" end
        return (e.n or "A battleground"):upper(), "#ffd100", Joined(bits)
    elseif e.kind == "lvl" then
        return "LEVEL " .. e.lvl, "#ffd100", "Reached in " .. Name(e.z)
    elseif e.kind == "gear" then
        bits[1] = "Kept on"
        if SLOT[e.slot] then bits[#bits + 1] = SLOT[e.slot] end
        if e.ilvl then bits[#bits + 1] = "item level " .. e.ilvl .. (e.was and (", was " .. e.was) or "") end
        return e.n or "New gear", LinkHex(e.link), Joined(bits)
    elseif e.kind == "roll" then
        local how = e.how == "greed" and "greed" or "need"
        return e.n or "Loot", LinkHex(e.link), e.roll and ("Won on a " .. how .. " roll of " .. e.roll) or "Won on a roll"
    end
end

-- More than four deeds on one spot show as one medallion with a count
-- (ReplayDraw's declutter); hovering it lists them all.
local Emblem, Toast, Quests

local function PileTip(self)
    local list = self.list
    if not list then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:AddLine(#list .. " here", 1, 0.82, 0)
    for _, m in ipairs(list) do
        local e = m.e
        if e.quiet then
            GameTooltip:AddLine("Quest turned in: " .. (e.n or "a quest"), 0.9, 0.85, 0.75)
        else
            local big, _, small = H.DeedWords(e)
            if big then GameTooltip:AddDoubleLine(big, small or "", 1, 1, 1, 0.75, 0.72, 0.65) end
        end
    end
    GameTooltip:Show()
end

local function Piles(film) -- (none over a battleground's film)
    local piles = not film and D.piles or {}
    for i, pile in ipairs(piles) do
        local b = V.pileBtns[i]
        if not b then
            b = CreateFrame("Button", nil, V.pileLayer)
            b:SetScript("OnEnter", PileTip)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            V.pileBtns[i] = b
        end
        b.list = pile.list
        Place(b, pile.x - pile.s / 2, pile.y - pile.s / 2, pile.s, pile.s)
        Say("+" .. pile.n, pile.x + pile.s * 0.5 + 2, pile.y + pile.s * 0.45, 14, "#ffd100", 1, 1, "l")
    end
    for i = #piles + 1, #V.pileBtns do V.pileBtns[i]:Hide() end
end
H._Piles = Piles


---------------------------------------------------------------------------
-- Moments (Joe, round 2): each deed pops with art of its own
---------------------------------------------------------------------------

local GOLD = "#ffd100"
-- a spring: 0 at a = 0, past 1, settling on 1
local function Pop(a, fx)
    if not fx then return 1 end
    if a <= 0 then return 0 end
    return 1 - exp(-a * 9) * cos(a * 15)
end
local function Tex(pool, file, x, y, w, h, r, g, b, al, l, rr, t, bb)
    local t0 = Take(pool)
    if file == "color" then
        t0:SetColorTexture(r, g, b, C01(al or 1))
        t0:SetVertexColor(1, 1, 1, 1)
    else
        t0:SetTexture(file)
        t0:SetVertexColor(r or 1, g or 1, b or 1, C01(al or 1))
    end
    t0:SetTexCoord(l or 0, rr or 1, t or 0, bb or 1)
    t0:SetRotation(0)
    Box(t0, pool.f, x, y, w, h)
    return t0
end
H._Pop = Pop

-- light: a soft gold glow, and a ring that runs out from it, at a
local function Burst(x, y, a, reach, al, r0, g0, b0)
    if a < 0 or a > 0.9 then return end
    r0, g0, b0 = r0 or 1, g0 or 0.8, b0 or 0.3
    local r = reach * (0.35 + 0.65 * (1 - exp(-a * 5)))
    Tex(V.mShine, ART .. "ring", x, y, r * 2, r * 2, r0, min(1, g0 + 0.06), min(1, b0 + 0.1), al * (1 - a / 0.9))
    Tex(V.mGlow, C.TEX_DOT, x, y, reach * 2.2, reach * 2.2, r0, g0, b0, al * 0.9 * (1 - a / 0.9))
end

-- A dungeon's own emblem (Dungeons tab art, style guide 6e).
local function DungeonArt(dg)
    local DG = ns.ChronDungeons
    if not (DG and DG.LIST and DG.CARD) then return end
    for _, d in ipairs(DG.LIST) do
        if d.id == dg then return DG.CARD[d.art] end
    end
end
H._DungeonArt = DungeonArt

-- The emblem above a run's card, on a green-enamel roundel lit its colour
-- (Joe, round 2: dungeons read green): it springs up as you go in, and flares
-- again as the last boss falls.
Emblem = function(e, a, al, cx, cy, fx)
    local R, gr, gg, gb = 128, 0.35, 1, 0.5
    local n, r = #e.bosses, R * Pop(a, fx)
    if fx then Burst(cx, cy, a, 150, al, gr, gg, gb) end
    Tex(V.mGlow, C.TEX_DOT, cx, cy, R * 2.2, R * 2.2, gr, gg, gb, al * 0.45)
    if fx and n > 0 then Burst(cx, cy, a - 0.35 - (min(5, n) - 1) * 0.5, 190, al, gr, gg, gb) end
    Tex(V.mArt, ART .. "plate-dg", cx, cy, r, r, 1, 1, 1, al)
    local em, c = r * 0.58, DungeonArt(e.dg)
    if c then
        Tex(V.mTop, c.file, cx, cy, em, em, 1, 1, 1, al, c.x / c.sw, (c.x + c.w) / c.sw, c.y / c.sh, (c.y + c.h) / c.sh)
    else
        Tex(V.mTop, ART .. "deeds", cx, cy, em, em, 1, 1, 1, al, 0, 1 / 8, 0, 1)
    end
end

-- Gear kept or a roll won: the game's loot-won toast. A dark plate, the
-- item's icon in its quality's colour, what happened over its name.
local function Icon(e)
    local id = e.id
    local f = id and ((C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)) or (GetItemIcon and GetItemIcon(id)))
    return f or "Interface\\Icons\\INV_Misc_QuestionMark"
end
-- 3.10 (Joe 2026-12-18, concept G: "I can't read them"): each toast stays
-- Plan.TOAST_FOR seconds (the clock runs slow meanwhile, ReplayPlan), two
-- close together stack, newest on top, and an item won then worn is one
-- toast that pops again in place. A louder moment ends them (0.3 s).
local TOAST_MAX, GAPY, LEAVE = 3, 86, 0.35
-- dark blue on the dark plate is hard to read: rare text is lifted
local LIFT = { ["#0070dd"] = "#288cff" }
H.Icon = Icon
function H.LootHex(q, link)
    local col = q and QUALITY[q] or LinkHex(link)
    return LIFT[col] or col
end
local function Toasts(S)
    if V.tFor == S then return V.tList end
    local Plan = ns.ReplayPlan
    local FOR = Plan.TOAST_FOR or 3.3
    local list, byRoll = {}, {}
    for _, e in ipairs(S.deeds or {}) do
        if e.dice then -- everyone's dice tell it
        elseif e.kind == "roll" or (e.kind == "gear" and not (e.won and byRoll[e.won] and e.u < byRoll[e.won].u1)) then
            local o = { e = e, u0 = e.u, u1 = e.u + FOR }
            list[#list + 1] = o
            if e.kind == "roll" then byRoll[e] = o end
        else
            local o = e.kind == "gear" and byRoll[e.won]
            if o then o.gear, o.re, o.u1 = e, e.u, e.u + FOR end
        end
    end
    -- one moment at a time: anything louder takes the spot
    local loud = {}
    for _, d in ipairs(S.deeds or {}) do
        if not d.quiet and (d.dice or d.kind ~= "gear" and d.kind ~= "roll") then loud[#loud + 1] = d.u end
    end
    for _, d in ipairs(S.ev or {}) do if d.u then loud[#loud + 1] = d.u end end
    for i, o in ipairs(list) do
        for _, lu in ipairs(loud) do
            if lu > o.u0 and lu < o.u1 then o.u1 = lu end
        end
        -- never more than three: the oldest goes early
        local later = list[i + TOAST_MAX]
        if later and later.u0 < o.u1 then o.u1 = later.u0 end
    end
    V.tFor, V.tList = S, list
    return list
end
H._Toasts = Toasts

local function DrawToast(i, o, u, y0, al, SH, fx)
    local e, gear = o.e, (o.gear and u >= o.re) and o.gear or nil
    local a = u - (gear and o.re or o.u0)
    local slide = fx and (1 - Ease(a * 4)) * 26 or 0
    if not gear and o.gear == nil and fx and u - o.u0 > 0.25 then slide = 0 end
    if gear then slide = 0 end -- it pops again where it is
    local col = e.q and QUALITY[e.q] or LinkHex(e.link)
    local head, foot, gain
    if e.kind == "roll" then
        local how = e.how == "greed" and "Greed" or "Need"
        head = gear and ("YOU WON" .. DOT .. "NOW WORN") or "YOU WON"
        foot = e.roll and (how .. " roll of " .. e.roll) or "Won on a roll"
        if gear and gear.ilvl then
            foot = foot .. DOT .. "item level " .. gear.ilvl
            if gear.was and gear.ilvl > gear.was then gain = "+" .. (gear.ilvl - gear.was) end
        end
    else
        head = "NEW GEAR" .. (SLOT[e.slot] and (DOT .. SLOT[e.slot]:upper()) or "")
        foot = e.ilvl and ("Item level " .. e.ilvl) or "Kept"
        if e.ilvl and e.was and e.ilvl > e.was then gain = "+" .. (e.ilvl - e.was) end
    end
    local name = e.n or "Loot"
    local ns_ = Width(name, 18) + 120 > 420 and 17 or 18
    local w = min(420, max(300, Width(name, ns_) + 120, Width(head, 12) + 120, Width(foot, 13) + 140))
    local h = 76
    local x0 = W / 2 - w / 2
    y0 = y0 + slide
    local p = V.toasts[i]
    Place(p, x0, y0, w, h)
    p:SetAlpha(al)
    local r, g, b = Hex(col)
    -- the edge flares in the item's colour as it lands, then stays a thin line of it
    local flash = fx and exp(-a * 3.5) or 0
    p:SetBackdropBorderColor(r, g, b, 0.55 + 0.45 * flash)
    -- the icon: a square in the quality's colour, the item's picture in it
    local ix, iy, is = x0 + 14 + 26, y0 + h / 2, 52
    Tex(V.mGlow, C.TEX_DOT, ix, iy, is * 2.4, is * 2.4, r, g, b, al * (0.3 + 0.6 * flash))
    Tex(V.mBack, "color", ix, iy, is + 4, is + 4, r, g, b, al)
    local t = Take(V.mArt)
    t:SetTexture(Icon(gear or e))
    t:SetTexCoord(0.07, 0.93, 0.07, 0.93)
    t:SetVertexColor(1, 1, 1, C01(al))
    t:SetRotation(0)
    Box(t, V.mArt.f, ix, iy, is, is)
    local tx = ix + is / 2 + 14
    Say(head, tx, y0 + 20, 12, GOLD, al, 1, "l")
    -- the name lands like crit text, big then snapping to size
    local crit = fx and (1 + 1.2 * exp(-a * 11)) or 1
    Say(name, tx, y0 + 41, ns_, LIFT[col] or col, al, crit, "l")
    Say(foot, tx, y0 + 61, 13, "#efe2c2", al, 1, "l")
    if gain then Say(gain, tx + Width(foot, 13) * 0.93 + 5, y0 + 61, 13, "#1eff00", al, 1, "l") end
    -- the shine runs across it once, as it lands
    if fx and a > 0.15 and a < 0.8 then
        local q = (a - 0.15) / 0.65
        Tex(V.mShine, ART .. "soft", x0 + w * q, y0 + h / 2, 70, h * 1.3, 1, 0.92, 0.65, al * 0.55 * sin(q * 3.1416))
    end
end

-- What the Spirit Healer has to say, by how many graveyards you've seen
-- tonight (Joe: "commentary is great"). After the tenth she keeps quiet.
local HEALS = { "It is not yet your time.", "You again.", "I kept your spot.", "Same time tomorrow?", "Should I just wait here?",
    "I named this spot after you.", "...", "I was on my break.", "The tenth one is free.", "That was the free one." }
H.HEALS = HEALS
local function Healer(S, u, X, Y)
    local h, al = D.Healer(S, u)
    if not h then return V.bubble:Hide() end
    local x, y = D.HealerAt(S, h, V.k, X, Y)
    Say("Spirit Healer", x, y - 46, 14, "#1eff00", al, 1, "c")
    local s = HEALS[h.nth or 1]
    al = al * Ease((u - h.u0 - Plan.SPIRIT.soul) * 7)
    if not s or al <= 0.01 then return V.bubble:Hide() end
    local w = Width(s, 18) * 1.06 + 34
    x = Clamp(x, w / 2 + 10, W - w / 2 - 10)
    Place(V.bubble, x - w / 2, y - 102, w, 38)
    V.bubble:SetAlpha(al)
    Say(s, x, y - 77, 18, "#ffffff", al, 1, "c")
end

Toast = function(S, u, SH, fx)
    local list = Toasts(S)
    local on, n = {}, 0
    for _, o in ipairs(list) do
        if o.u0 <= u and u < o.u1 + LEAVE then on[#on + 1] = o end
        if o.u0 > u then break end
    end
    -- stacked oldest at the bottom; one leaving lets the rest ease down
    local base = SH - 150
    for k, o in ipairs(on) do
        local lift = 0
        for j = 1, k - 1 do
            local q = on[j]
            lift = lift + (u < q.u1 and 1 or 1 - Ease((u - q.u1) / 0.3))
        end
        local y0 = base - GAPY * lift
        local al
        if u < o.u1 then
            al = Ease((u - o.u0) * 5)
        else
            local g = (u - o.u1) / LEAVE
            al = 1 - Ease(g)
            y0 = y0 + 20 * Ease(g)
        end
        n = n + 1
        if n <= #V.toasts and al > 0.004 then
            DrawToast(n, o, u, y0, al, SH, fx)
        else
            n = n - 1
        end
    end
    for i = n + 1, #V.toasts do V.toasts[i]:Hide() end
end

-- A quest turned in: the game's gold "?" springs up over its seal, the
-- quest's name under it, then it drops into the seal.
local QUEST_FOR = 1.5
local QGAP, QLINES = 0.4, 3
-- Quests in quick succession (Joe, round 4): each still gets its own pop
-- and its own line, like the game's scrolling combat text. A quest that comes
-- while one is showing waits its turn, QGAP behind it; the lines stack, the
-- newest at the bottom, the oldest sliding up and out past QLINES.
local function Chains(S)
    if V.qFor == S then return V.qChains end
    local chains, chain, last = {}, nil, nil
    for _, e in ipairs(S.deeds or {}) do
        if e.quiet and not e.spree then
            local su = e.u
            if last and e.u < last + QUEST_FOR then
                su = max(e.u, last + QGAP)
            else
                chain = {}
                chains[#chains + 1] = chain
            end
            chain[#chain + 1] = { e = e, su = su }
            last = su
        end
    end
    -- one moment at a time: a louder deed cuts a run of quests short
    for _, c in ipairs(chains) do
        c.lim = c[#c].su + QUEST_FOR
        for _, d in ipairs(S.deeds) do
            if not d.quiet and d.u >= c[1].e.u then c.lim = min(c.lim, d.u) break end
        end
    end
    V.qFor, V.qChains = S, chains
    return chains
end
H._Chains = Chains

Quests = function(S, u, X, Y, SH, fx)
    local chain
    for _, c in ipairs(Chains(S)) do
        if c[1].su <= u and u < c.lim then chain = c break end
    end
    if not chain then return end
    local shown, newest = {}, nil
    for _, q in ipairs(chain) do
        if q.su <= u and u < q.su + QUEST_FOR then shown[#shown + 1] = q end
        if q.su <= u then newest = q end
    end
    if not newest then return end
    -- over the spot where it was handed in (you were there), not its fanned seal
    local pos = { x = X + newest.e.px * V.k, y = Y + newest.e.py * V.k - 14 }
    local out = C01((chain.lim - u) / 0.25)
    local a = u - newest.su
    -- the "?": pops again for each quest, and drops into its seal after the last
    local last = newest == chain[#chain] and #shown <= 1
    local into = (last and chain.lim >= newest.su + QUEST_FOR) and C01((a - (QUEST_FOR - 0.3)) / 0.3) or 0
    local s = Pop(a, fx) * (1 - 0.8 * into)
    -- the "?" lifts as the stack under it grows, so the lines stay clear of
    -- it and of you (art director)
    local from = max(1, #shown - QLINES + 1)
    local rows = #shown - from + 1 + (from > 1 and 1 or 0)
    -- (it eases up over the new line's first 0.12 s, with the lines' slide)
    local lift = 22 * max(0, rows - 1) - ((fx and rows > 1 and #shown <= QLINES) and 22 * (1 - Ease(a * 8)) or 0)
    -- the whole stack stands above the seal (and you): its last line 30 px over it
    local x, y = pos.x, pos.y - (92 + lift) * (1 - into)
    -- one "?" for each quest on show, side by side, never on top of each
    -- other (Joe): the newest pops in on the right, the others move over
    -- for it and settle smaller
    local nq = #shown - from + 1
    local step = 58
    local glide = fx and step / 2 * (1 - Ease(a * 7)) or 0
    for k = from, #shown do
        local q = shown[k]
        local i = k - from -- 0 .. nq - 1
        local qx = Clamp(x, 170, W - 170) + (i - (nq - 1) / 2) * step + (nq > 1 and glide or 0)
        if q == newest then
            if fx then Burst(qx, y, a, 46, 0.8 * out) end
            Tex(V.mTop, ART .. "quest", qx, y, 64 * s, 64 * s, 1, 1, 1, (1 - into * 0.7) * out)
        else
            local qa = u - q.su
            local fade = Ease((QUEST_FOR - qa) * 4)
            -- it steps down to its smaller size as the new one comes, with the glide
            local just = (fx and k == #shown - 1) and (1 - Ease(a * 7)) or 0
            local qs = 48 + 16 * just
            Tex(V.mTop, ART .. "quest", qx, y + 4 * (1 - just), qs, qs, 1, 1, 1, (0.8 + 0.2 * just) * fade * out)
        end
    end
    -- the lines, under the "?": the newest lands big and snaps to size
    local tx = Clamp(x, 170, W - 170)
    local more = from - 1
    local slide = (#shown > QLINES and fx) and 22 * (1 - Ease(a * 8)) or 0
    local row = 0
    if more > 0 then
        Say("+" .. more .. " more", tx, y + 62 + slide, 14, "#efe2c2", out, 1, "c", nil, "THICKOUTLINE")
        row = 1
    end
    for k = from, #shown do
        local q = shown[k]
        local qa = u - q.su
        -- an older line keeps its full outline; it dims by its colour, and
        -- only goes in its last moment (art director: faded text vanished on light maps)
        local wa = Ease(qa * 6) * Ease((QUEST_FOR - qa) * 8) * out
        local crit = (fx and q == newest) and (1 + 1.1 * exp(-qa * 11)) or 1
        local ly = y + 62 + row * 22 + slide
        Say("Quest complete: " .. (q.e.n or "a quest"), tx, ly, q == newest and 20 or 16,
            q == newest and GOLD or "#d8c27e", wa, crit, "c", nil, "THICKOUTLINE")
        row = row + 1
    end
end

-- 3.10 (Joe 2026-12-18, concept F): a burst of quests is counted like a
-- combo. Each turn-in adds a gold "?" to a row over you, its line pops like
-- crit text, a counter climbs and a gold bar fills; then the row flies
-- together into one "!" and the count slams in. Everything stands over
-- your spot on the ground (style guide 10); the seals stay pinned there.
local function Spree(e, a, dur, X, Y, SH, fx)
    local P = ns.ReplayPlan.SPREE
    local qs = e.quests
    local n = min(#qs, P.max)
    local ax, ay = X + e.px * V.k, Y + e.py * V.k
    local cx = Clamp(ax, 220, W - 220)
    local out = Ease((dur - a) * 3)              -- it all goes in the hold's last third of a second
    local inA = Ease(a * 6)
    local slam = P.lead + P.step * n + P.slam - 0.45 -- the row starts to gather
    local land = slam + 0.25                     -- the "!" and the words land
    -- how many are counted so far, and how long since the newest
    local got = 0
    for i = 1, n do if a >= P.lead + P.step * (i - 1) then got = i end end
    local na = got > 0 and a - (P.lead + P.step * (got - 1)) or 0
    -- centres, stacked over you with clear space between (spacing S1/S2):
    -- the row of "?" (or the "!"), the label, the bar, the line or the count
    local rowY, bangY, labelY, barY, lineY, countY = ay - 200, ay - 240, ay - 178, ay - 146, ay - 114, ay - 108
    -- the bar: a dark back, a gold fill that eases on, its tip flaring
    local bw = 300
    local fill = got > 0 and (got - 1 + Ease(na * 5)) / n or 0
    local full = a >= land and 1 or 0
    Tex(V.mBack, "color", cx, barY, bw + 6, 14, 0.04, 0.03, 0.02, 0.85 * inA * out)
    Tex(V.mBack, "color", cx, barY, bw + 2, 10, 0.4, 0.29, 0.08, 0.9 * inA * out)
    local fw = bw * Clamp(fill, 0, 1)
    if fw > 0.5 then
        Tex(V.mArt, "color", cx - bw / 2 + fw / 2, barY, fw, 8, 1, 0.82, 0, inA * out)
        if fx then
            local tip = got > 0 and exp(-na * 6) or 0
            Tex(V.mShine, C.TEX_DOT, cx - bw / 2 + fw, barY, 40, 40, 1, 0.85, 0.3, 0.9 * tip * out)
        end
    end
    if fx and full > 0 then
        Tex(V.mGlow, C.TEX_DOT, cx, barY, bw * 1.25, 60, 1, 0.75, 0.2, 0.55 * Ease((a - land) * 4) * out)
    end
    if a < land then
        -- the row of "?": the newest pops in on the right, the others move over and settle smaller
        local step = 54
        local gather = Clamp((a - slam) / 0.25, 0, 1)
        local glide = fx and step / 2 * (1 - Ease(na * 7)) or 0
        for i = 1, got do
            local k = i - (got + 1) / 2
            local qx = cx + k * step + (got > 1 and i < got and glide or 0)
            qx = Mix(qx, cx, Ease(gather))
            local newest = i == got
            local s = newest and 64 * Pop(na, fx) or 44
            if newest and fx and na < 0.9 then Burst(qx, rowY, na, 46, 0.8) end
            Tex(V.mTop, ART .. "quest", qx, rowY, s, s, 1, 1, 1, inA * (1 - gather * 0.6))
        end
        -- the newest turn-in's line, like the game's combat text
        if got > 0 then
            local q = qs[got]
            local crit = fx and (1 + 1.1 * exp(-na * 11)) or 1
            local la = Ease(na * 6) * (1 - gather)
            Say("Quest complete: " .. (q.n or "a quest"), cx, lineY + 20 * 0.34, 20, GOLD, la, crit, "c", nil, "THICKOUTLINE")
            -- the one before it sinks away under it (never back over the bar)
            if got > 1 and na < 0.35 then
                local p = qs[got - 1]
                Say("Quest complete: " .. (p.n or "a quest"), cx, lineY + 24 + 14 * Ease(na * 3) + 16 * 0.34, 16, "#d8c27e",
                    (1 - Ease(na * 3)) * (1 - gather), 1, "c", nil, "THICKOUTLINE")
            end
        end
        -- the combo, warming from gold to orange as it climbs
        if got >= 2 then
            local f = Clamp((got - 2) / 4, 0, 1)
            local r1, g1, b1 = 1, Mix(0.82, 0.6, f), Mix(0, 0.12, f)
            local hex = ("#%02x%02x%02x"):format(floor(r1 * 255), floor(g1 * 255), floor(b1 * 255))
            local k = fx and (1 + 0.8 * exp(-na * 10)) or 1
            local size = 24 + 2 * got
            Say(TIMES .. got, cx + (got * 54) / 2 + 34, rowY + size * 0.34, size, hex, inA * (1 - gather), k, "l")
        end
    else
        -- the slam: one "!" and the count
        local sa = a - land
        local s = 96 * Pop(sa, fx)
        local by = Mix(rowY, bangY, Ease(sa * 6)) -- it rises as it forms, clear of the words
        if fx then Burst(cx, by, sa, 110, 0.9 * out) end
        Tex(V.mTop, ART .. "bang", cx, by, s, s, 1, 1, 1, out)
        local crit = fx and (1 + 1.3 * exp(-sa * 11)) or 1
        Say("TURN-IN SPREE", cx, labelY + 20 * 0.34, 20, GOLD, Ease(sa * 6) * out, 1, "c")
        Say(#qs .. " QUESTS", cx, countY + 40 * 0.34, 40, "#ff9a1f", Ease(sa * 8) * out, crit, "c")
    end
end
H._Spree = Spree

local function Deed(S, u, X, Y, SH, fx)
    Toast(S, u, SH, fx)
    Quests(S, u, X, Y, SH, fx)
    local e
    for _, d in ipairs(S.deeds or {}) do
        if d.u > u then break end
        if not d.quiet and u < (d.u1 or d.u) then e = d end
    end
    if not (e and e.kind == "run" and #e.bosses > 0) then V.bosses:Hide() end
    if not (e and e.trip) then ns.ReplayInside.Hide() end
    if not (e and e.film) then ns.BattleFilm.Hide(V.match) end
    if not e then return end
    local a, dur = u - e.u, e.u1 - e.u
    local cardA = Ease(a * 5) * Ease((dur - a) * 4)
    if e.dice then return ns.ReplayDice.Draw(e.dice, a, SH, fx) end
    if e.kind == "gear" or e.kind == "roll" then return end -- its toast (Toast, above)
    if e.trip then return ns.ReplayInside.Draw(e, a, X + e.px * V.k, Y + e.py * V.k, SH, fx) end
    if e.film then
        ns.BattleFilm.Draw(V.match, e.film, a, SH, fx, X + e.px * V.k, Y + e.py * V.k)
        return e.film, a
    end
    if e.kind == "spree" then return Spree(e, a, dur, X, Y, SH, fx) end
    -- the moment happens where you are (Joe, round 3): its emblem over your
    -- spot, its words with it, and they land like the game's crit text, big
    -- then snapping to size
    local ax, ay = X + e.px * V.k, Y + e.py * V.k
    local crit = fx and (1 + 1.3 * exp(-a * 11)) or 1
    local big, col, small = H.DeedWords(e)
    if e.kind == "lvl" then
        -- under the ding, rising a little as it lands
        local ty = ay + 46 - (fx and 8 * Ease(a * 2) or 8)
        Say(big, ax, ty, 34, col, cardA, crit, "c")
        Say(small, ax, ty + 30, 17, "#efe2c2", cardA * Ease((a - 0.15) * 5), 1, "c", nil, "THICKOUTLINE")
        return
    end
    local cx = Clamp(ax, 196, W - 196)
    local cy = Clamp(ay - 30, 96, SH - 240)
    Emblem(e, a, cardA, cx, cy, fx)
    Say(big, cx, cy + 92, 30, col, cardA, crit, "c")
    Say(small, cx, cy + 122, 18, "#efe2c2", cardA * Ease((a - 0.15) * 5), 1, "c", nil, "THICKOUTLINE")
    if e.kind == "run" and #e.bosses > 0 then
        local n = min(5, #e.bosses)
        local wide = 0
        for i = 1, n do wide = max(wide, Width(e.bosses[i].n, 15)) end
        local pw = 44 + wide + 22
        -- beside the emblem, on whichever side has room
        local x, y = cx + 64 + 18, cy - (n - 1) * 11
        if x + pw > W - 8 then x = cx - 64 - 18 - pw end
        x = x + 10
        Place(V.bosses, x - 10, y - 19, pw, n * 22 + 12)
        V.bosses:SetAlpha(cardA)
        for i, b in ipairs(e.bosses) do
            if i > 5 then break end
            local ba = Ease((a - 0.35 - (i - 1) * 0.5) * 4) * Ease((dur - a) * 4)
            local q = y + (i - 1) * 22
            Say(HM(b.t - e.t), x + 34, q, 15, "#efe2c2", ba, 1, "r")
            Say(b.n, x + 44, q, 15, i == #e.bosses and "#ffd100" or "#ffffff", ba, 1, "l")
        end
    end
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

-- Hovering a name in the roll: who they were and the score so far.
local function NameTip(self)
    local v = self.v
    if not v then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local r, g, b = Hex(v.unnamed and "#cfc6b4" or ClassHex(v.c))
    GameTooltip:AddLine(v.n, r, g, b)
    local who = Who(v)
    if who ~= "" then GameTooltip:AddLine(who, 1, 1, 1) end
    local function Times(n) return n == 1 and "once" or n == 2 and "twice" or (n .. " times") end
    if v.k > 0 then GameTooltip:AddLine((v.unnamed and "Slain " or "You slew them ") .. Times(v.k), 1, 0.82, 0) end
    if v.d > 0 then GameTooltip:AddLine("They slew you " .. Times(v.d), 1, 0.42, 0.36) end
    GameTooltip:Show()
end

-- Fit a name into width w at size px, shortening it with an ellipsis.
local function Fit(s, px, w)
    if Width(s, px) <= w then return s end
    local out = s
    while #out > 3 and Width(out .. MORE, px) > w do
        out = out:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    end
    return out .. MORE
end

local function Roll(S, u, f, fx, al)
    if V.namesAt ~= D.V.evN then
        V.names, V.namesAt = Plan.Names(S, u), D.V.evN
        V.fit = {}
    end
    local l = V.names
    V.nameBtns = V.nameBtns or {}
    if #l == 0 or al <= 0.004 then
        V.roll:Hide()
        for _, b in ipairs(V.nameBtns) do b:Hide() end
        return
    end
    local w = 212
    local x, y = W - w - 14, 14 + 33 * Ease(f)
    local more, n = #l - ROWS, min(#l, ROWS)
    Place(V.roll, x, y, w, 38 + n * 23 + (more > 0 and 22 or 0))
    V.roll:SetAlpha(al)
    Pin("kill", x + w - 62, y + 17, 12, al)
    Pin("death", x + w - 24, y + 16, 13, al)
    Say("Names", x + 12, y + 22, 15, "#ffd100", al, 1, "l")
    local grow = Ease((u - l[1].u) / 0.35)
    for i = 1, n do
        local v = l[i]
        local q, a = y + 46 + (i - 1) * 23, u - v.u
        local hot = (i == 1 and fx) and 1 + 0.5 * exp(-a * 6) or 1
        local alpha = i == 1 and grow * al or al
        if i == 1 then
            local t = Take(V.rows)
            t:SetColorTexture(1, 0.745, 0.235, 0.34 * exp(-a * 1.4) * al)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", V.stage, "TOPLEFT", x + 3, -(q - 16))
            t:SetSize(w - 6, 22)
        end
        V.fit[v] = V.fit[v] or Fit(v.n, 15, w - 92)
        Say(V.fit[v], x + 12, q, 15, v.unnamed and "#cfc6b4" or ClassHex(v.c), alpha, hot, "l")
        if v.k > 0 then Say(tostring(v.k), x + w - 62, q, 15, "#ffd100", alpha, v.k > 1 and hot or 1) end
        if v.d > 0 then Say(tostring(v.d), x + w - 24, q, 15, "#ff6a5c", alpha) end
        local b = V.nameBtns[i]
        if not b then
            b = CreateFrame("Button", nil, V.pileLayer)
            b:SetScript("OnEnter", NameTip)
            b:SetScript("OnLeave", function() GameTooltip:Hide() end)
            V.nameBtns[i] = b
        end
        local was = b.v
        b.v = v
        Place(b, x + 3, q - 16, w - 6, 22)
        -- a new name slid under the pointer: say who it is now
        if was ~= v and GameTooltip.IsOwned and GameTooltip:IsOwned(b) then NameTip(b) end
    end
    for i = n + 1, #V.nameBtns do V.nameBtns[i]:Hide() end
    if more > 0 then Say(("and %d more"):format(more), x + 12, y + 44 + n * 23 + 2, 14, "#d9c79d", al, 1, "l") end
end

-- Under the totals (3.10.5; Joe, 2026-12-22): the game's button saves the
-- campaign to your favorites, and gives way to words that say it's there.
-- Nothing on a friend's campaign, or on the last hours.
local SAVE = { w = 168, h = 26, at = 1.6 }
local function SaveTip(self)
    self.over = true
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:AddLine("Save to favorites", 1, 0.82, 0)
    GameTooltip:AddLine("Keeps this campaign for good, and lists it under Favorites in your Chronicle.", 1, 1, 1, true)
    GameTooltip:Show()
end
local function SaveLeft(self)
    if self.over then GameTooltip:Hide() end
    self.over = false
end
function H.SaveHeld() return V.save and V.save:IsShown() and V.save.over or false end

local function Save(a, y)
    local c, b = ns.Replay.camp, V.save
    if not c or a < SAVE.at then
        if b then b:Hide() end
        return
    end
    if c.fav then
        if b then b:Hide() end
        local mine = V.saved == c
        Slam(mine and "Saved to your favorites" or "One of your favorites", W / 2, y, 20, "#ffd100",
            mine and GetTime() - V.savedAt or a - SAVE.at, 1e9, nil, "THICKOUTLINE")
        return
    end
    if not b then
        b = CreateFrame("Button", nil, V.saveLayer, "UIPanelButtonTemplate")
        b:SetText("Save to favorites")
        b:SetScript("OnEnter", SaveTip)
        b:SetScript("OnLeave", SaveLeft)
        b:SetScript("OnHide", SaveLeft)
        b:SetScript("OnClick", function()
            local camp = ns.Replay.camp
            if not camp then return end
            ns.Campaign.SetFavorite(camp, true)
            V.saved, V.savedAt = camp, GetTime()
            ns.Replay.idle = 0
            ns.Replay.PlayKit(877, 0.8)
        end)
        V.save = b
    end
    Place(b, W / 2 - SAVE.w / 2, y - SAVE.h / 2, SAVE.w, SAVE.h)
    b:SetAlpha(Ease((a - SAVE.at) * 4))
end

-- The end: the totals, the best streak, the top rival, the whole roll.
local function End(S, a, SH)
    -- 3.10 short ending: the day's route shows through as the camera pulls
    -- out over it (ReplayPlan.Shot), so the dark is lighter than the old card's
    V.dark = max(V.dark, Ease(a * 3) * 0.5)
    local L = S.ev[#S.ev]
    local title = S.stay and (Name(S.stay) .. ", " .. S.src.day) or S.src.title
    local head, calm = ns.ReplayVoice.End(S)
    Slam(title, W / 2, SH / 2 - 104, 22, "#efe2c2", a - 0.15, 99, MORPH)
    Slam(head, W / 2, SH / 2 - 50, 46, "#ffd100", a - 0.15, 99, nil, "THICKOUTLINE")
    if calm then
        Slam(calm, W / 2, SH / 2, 22, "#efe2c2", a - 0.6, 99, nil, "THICKOUTLINE")
        return Save(a, SH / 2 + 34)
    end
    Slam(L.k .. " slain", W / 2 - 130, SH / 2 + 14, 42, "#ffd100", a - 0.45, 99)
    Slam(L.d .. " fallen", W / 2 + 130, SH / 2 + 14, 42, "#ff6a5c", a - 0.65, 99)
    local rival
    for _, e in ipairs(S.ev) do
        if e.n and (e.vk or 0) + (e.vd or 0) > 1 then rival = e end
    end
    local bits = {}
    if (S.best or 0) > 1 then bits[#bits + 1] = "Best streak " .. S.best end
    bits[#bits + 1] = Miles((Plan.Gone(S, 1e12))) .. " on foot"
    if rival then
        local name, k, d = "|cff" .. ClassHex(rival.c):sub(2) .. rival.n .. "|r", rival.vk or 0, rival.vd or 0
        bits[#bits + 1] = d > k and ("%s leads %d to %d"):format(name, d, k) or k > d and ("You lead %s %d to %d"):format(name, k, d)
            or ("%s, %d each"):format(name, k)
    end
    -- (3.10 short ending, art director: over the route the small lines take the title's heavy outline)
    Slam(table.concat(bits, DOT), W / 2, SH / 2 + 66, 20, "#efe2c2", a - 0.9, 99, nil, "THICKOUTLINE")
    local all = {}
    for _, v in ipairs(Plan.Names(S, 1e12)) do
        if v.k > 0 and not v.unnamed then all[#all + 1] = v end
    end
    table.sort(all, function(p, q) if p.k ~= q.k then return p.k > q.k end return p.n < q.n end)
    local s = {}
    -- who you slew, said so (art director 1b), each name in its class's ink
    for i = 1, min(12, #all) do
        local v = all[i]
        s[i] = "|cff" .. ClassHex(v.c):sub(2) .. v.n .. "|r" .. (v.k > 1 and (" " .. TIMES .. v.k) or "")
    end
    if #s > 0 then s[1] = "Slain: " .. s[1] end
    local lines = { table.concat(s, DOT, 1, min(6, #s)), #s > 6 and table.concat(s, DOT, 7, #s) or "" }
    if #all > 12 then lines[2] = lines[2] .. DOT .. ("and %d more"):format(#all - 12) end
    for i, text in ipairs(lines) do Slam(text, W / 2, SH / 2 + 112 + (i - 1) * 28, 17, "#d9c79d", a - 1.2, 99, nil, "THICKOUTLINE") end
    Save(a, SH / 2 + 112 + (#s > 6 and 2 or #s > 0 and 1 or 0) * 28 + 12)
end

---------------------------------------------------------------------------
-- A tick
---------------------------------------------------------------------------

-- o: what ReplayDraw.Frame returned. f: how much of a fight the shot is.
-- show: how much of all this shows (it goes as the replay hands back to
-- the real map).
function H.Frame(S, u, o, f, show)
    show = show or 1
    if V.shown ~= show then
        for _, l in ipairs(V.layers) do l:SetAlpha(show) end
        V.shown = show
    end
    local SH, fx = D.V.SH, o.fx
    local me, e0, age = o.me, o.e0, o.age
    V.k, V.dark = o.k, 0
    -- colour drains when you die, and comes back when you do
    local drain = o.drain
    V.veil:SetColorTexture(0.043, 0.051, 0.071, drain * 0.22)
    local vig = max(drain * 0.78, fx and Clamp(f, 0, 1) * 0.38 or 0, o.creepVig or 0)
    V.vig:SetVertexColor(0, 0, 0, C01(vig))
    V.hot:Hide() -- clean map: no screen-edge colored wash
    -- the letterbox of a fight (gently squeezes further on high-stakes 3+ streaks)
    local bh = 44 * Clamp(f, 0, 1.25)
    if bh > 0.5 then
        V.top:ClearAllPoints()
        V.top:SetPoint("TOPLEFT", V.stage, "TOPLEFT", 0, 0)
        V.top:SetSize(W, bh)
        V.bottom:ClearAllPoints()
        V.bottom:SetPoint("BOTTOMLEFT", V.stage, "TOPLEFT", 0, -SH)
        V.bottom:SetSize(W, bh)
        V.top:Show() V.bottom:Show()
        if bh > 22 then
            for _, pk in ipairs(S.pockets or {}) do
                if pk.tier == 3 and pk.pl and pk.pl ~= "" and pk.u0 and u >= pk.u0 - 2 and u <= pk.u1 + 1.2 then
                    local pa = Ease((u - (pk.u0 - 2)) * 2.5) * Ease((pk.u1 + 1.2 - u) * 2)
                    Say("WARZONE   \194\183   " .. pk.pl:upper(), W / 2, bh / 2 + 4, 12, "#e8c47a", pa * 0.92, 1, "c", nil, "OUTLINE")
                    break
                end
            end
        end
    else
        V.top:Hide() V.bottom:Hide()
    end
    local film, fv = Deed(S, u, o.X0, o.Y0, SH, fx)
    Healer(S, u, o.X0, o.Y0)
    if me.fly then Jump(me, u, o.X0, o.Y0) end
    if not ns.ReplayInside.Shown() then Pictures(S, u, o.X0, o.Y0) end
    Piles(film)
    if e0 then Tell(e0, age, SH, o.X0 + e0.px * o.k, o.Y0 + e0.py * o.k) end
    Speak(S, u)
    -- a battleground's banners come down over the count, and its field has no
    -- room for the names
    local free = 1 - ns.ReplayDice.Covered()
    local seen = (film and 1 - ns.BattleFilm.Covered(film, fv) or 1) * free
    if V.counted ~= seen * show then
        V.counted = seen * show
        V.marks.f:SetAlpha(V.counted)
        V.stats:SetAlpha(seen)
    end
    V.pool = V.pwords
    Stats(S, u, me.t, e0, f, fx)
    Roll(S, u, f, fx, film and max(1 - Ease(fv / 0.25), Ease((fv - film.L + 0.35) / 0.35)) or free)
    V.pool = V.words
    local a = u - S.over
    if a > 0 then End(S, a, SH) elseif V.save then V.save:Hide() end
    -- flashes: 1-frame dark beat on big impacts, warm kill/death flash, jump light, end dark
    local fr, fg, fb, fa = 0, 0, 0, 0
    if fx and e0 then
        local isBig = e0.beat == "streak" or e0.beat == "streakEnd"
        if isBig and age < 0.045 then
            fr, fg, fb, fa = 0.02, 0.012, 0.008, 0.42
        else
            local adj = isBig and (age - 0.045) or age
            local c = e0.kind == "death" and "#b8140d" or ((e0.run or 0) >= 5 and "#ffaa44" or "#fff0c4")
            local base = e0.kind == "fall" and 0.10 or e0.kind == "death" and 0.80 or (e0.tier == 1 and 0.38 or 0.64)
            fa = base - adj * (e0.kind == "kill" and 10 or 5.5)
            fr, fg, fb = Hex(c)
        end
    end
    V.flash:SetColorTexture(fr, fg, fb, C01(fa))
    -- the end's dark covers the panels too, under its own words
    V.endVeil:SetColorTexture(0.031, 0.02, 0.012, C01(V.dark))
    Done(V.motes) Done(V.rims) Done(V.stones) Done(V.crests) Done(V.bands) Done(V.marks) Done(V.rows) Done(V.pwords) Done(V.words)
    for _, p in ipairs({ V.mGlow, V.mBack, V.mArt, V.mTop, V.mShine }) do Done(p) end
    ns.ReplayDice.Tick()
end

function H.Reset()
    V.seen, V.names, V.namesAt, V.qFor, V.tFor = {}, nil, nil, nil, nil
end

function H.Clear()
    for _, p in ipairs({ V.motes, V.rims, V.stones, V.crests, V.bands, V.marks, V.rows, V.pwords, V.words, V.mGlow, V.mBack, V.mArt, V.mTop, V.mShine }) do
        if p then p.n = 0 Done(p) end
    end
    if V.stats then V.stats:Hide() V.roll:Hide() V.bosses:Hide() end
    if V.save then V.save:Hide() end
    if V.bubble then V.bubble:Hide() end
    ns.ReplayDice.Tick()
    ns.ReplayInside.Hide()
    ns.BattleFilm.Hide(V.match)
    for _, t in ipairs(V.toasts or {}) do t:Hide() end
    for _, b in ipairs(V.pileBtns or {}) do b:Hide() end
end
