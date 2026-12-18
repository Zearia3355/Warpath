-- Warpath: BattleReplay
-- A battleground match played back on the game's map window (3.10; Joe
-- approved concept 1 on 2026-12-18, with the game's own base symbols in the
-- seals). It plays the timeline Battle.lua records (m.tl), so it shows only
-- what the game let an addon read during the match:
--
--   * the five bases changing hands (the battleground's own messages), a
--     ring of 30 beads filling over the 60 s a base is contested
--   * the score race (the score widget, read every 5 s, eased between reads)
--   * you: the base you were at (the subzone; never your position, so
--     between bases the arrow slides along a straight line, dimmed), a
--     skull where you died (the release spot)
--   * your assaults, defends and banners that held as toasts that slow the
--     clock (the loot toasts' rule), everyone else's takes as one line
--   * the end: the result and your figures from the final scoreboard
--
-- Never anyone else's position, kills or deaths: the game hides them.
-- Same frame family as the campaign replay (Replay.lua): over the map
-- window, its bar at the foot; this file is self-contained.
local ADDON, ns = ...
local C, Battle = ns.C, ns.Battle

local BR = { active = false }
ns.BattleReplay = BR

local W, H, BAR = 1002, 668, 44
local floor, min, max, abs = math.floor, math.min, math.max, math.abs
local FRIZ = "Fonts\\FRIZQT__.TTF"
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\"
local POI = "Interface\\Minimap\\POIIcons"
local SKULL = "Interface\\TargetingFrame\\UI-TargetingFrame-Skull"
local DOT = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"

BR.REAL = 75          -- 1x: the whole match in about this many seconds
BR.SLOW, BR.HOLD = 0.35, 3.3   -- your own deed: the clock at 0.35x for 3.3 s
BR.LINE = 2.0         -- a line at the top stays this many seconds (lead/herald 2.6)
BR.BEADS = 30         -- one bead a 2 s of a base's 60 s
local SPEEDS = { [1] = 2, [2] = 4, [4] = 0.5, [0.5] = 1 }

local COL = { Alliance = { 0.23, 0.48, 0.88 }, Horde = { 0.82, 0.20, 0.17 }, none = { 0.52, 0.49, 0.42 } }
local INK = { Alliance = { 0.55, 0.72, 1 }, Horde = { 1, 0.48, 0.42 } }
local GOLD = { 1, 0.78, 0.12 }
local OTHER = { Alliance = "Horde", Horde = "Alliance" }
-- where each side comes in, on Arathi's map (fractions): your arrow's start
local START = { AB = { Horde = { 0.668, 0.735 }, Alliance = { 0.31, 0.12 } } }
local MAPS = { AB = 1461 }

---------------------------------------------------------------------------
-- The plan: the timeline turned into what's on screen when (pure data)
---------------------------------------------------------------------------

local function Clock(s)
    s = max(0, floor(s + 0.5))
    return ("%d:%02d"):format(floor(s / 60), s % 60)
end
BR.Clock = Clock

-- m -> plan, or nil and why. Times are seconds from the gates (from coming
-- in when you joined after them).
function BR.Plan(m)
    local tl = m and m.tl
    if type(tl) ~= "table" or #tl == 0 then return nil, "This match has no replay." end
    if not (Battle.PLACES[m.bg] and MAPS[m.bg]) then return nil, "Only Arathi Basin can be replayed so far." end
    local g0 = 0
    for _, e in ipairs(tl) do if e[2] == "g" then g0 = e[1] break end end
    local side = m.side == "Alliance" and "Alliance" or "Horde"
    local P = { bg = m.bg, side = side, foe = OTHER[side], map = MAPS[m.bg], ev = {}, score = {}, you = {},
        deaths = {}, toasts = {}, lines = {}, gaps = {}, m = m }
    local last = 0
    for _, e in ipairs(tl) do
        local u, k = max(0, (e[1] or 0) - g0), e[2]
        if k == "a" or k == "d" or k == "t" then
            if Battle.PlaceBy(m.bg, "key", e[3]) and COL[e[4] or ""] then
                P.ev[#P.ev + 1] = { u = u, k = k, b = e[3], s = e[4], me = e[5] == 1 }
            end
        elseif k == "s" then P.score[#P.score + 1] = { u = u, e[3] or 0, e[4] or 0 }
        elseif k == "z" then P.you[#P.you + 1] = { u = u, at = e[3] }
        elseif k == "x" then
            local d = { u = u, b = e[3], x = e[4], y = e[5] }
            if not (d.x and d.y) then
                local p = Battle.PlaceBy(m.bg, "key", e[3])
                if p then d.x, d.y = Battle.PlaceAt(m.bg, p.key) d.x, d.y = d.x + 0.012, d.y - 0.012 end
            end
            P.deaths[#P.deaths + 1] = d
            P.you[#P.you + 1] = { u = u, at = "dead", d = d }
        elseif k == "v" then P.you[#P.you + 1] = { u = u, at = "alive" }
        elseif k == "h" then if COL[e[3] or ""] then P.lines[#P.lines + 1] = { u = u, k = "h", s = e[3] } end
        elseif k == "r" then P.gaps[#P.gaps + 1] = u
        elseif k == "e" then P.over = P.over or u end
        last = max(last, u)
    end
    P.len = max(30, P.over or last)
    -- the final score, when the scoreboard's is known (m.score: yours, theirs)
    if m.score and m.score[1] and m.score[2] then P.score[#P.score + 1] = { u = P.len, m.score[1], m.score[2] } end
    table.sort(P.score, function(a, b) return a.u < b.u end)
    -- your banners that held: a take of the base you assaulted last, with
    -- no defence between
    local mineOn = {}
    for _, e in ipairs(P.ev) do
        if e.k == "a" then mineOn[e.b] = e.me and e or nil
        elseif e.k == "d" then mineOn[e.b] = nil
        elseif e.k == "t" then
            if mineOn[e.b] and e.s == side then e.held = mineOn[e.b] end
            mineOn[e.b] = nil
        end
    end
    for _, e in ipairs(P.ev) do
        if e.me or e.held then P.toasts[#P.toasts + 1] = { u = e.u, e = e }
        elseif e.k == "t" then P.lines[#P.lines + 1] = { u = e.u, k = "t", s = e.s, b = e.b } end
    end
    for _, d in ipairs(P.deaths) do
        local back
        for _, y in ipairs(P.you) do if y.u >= d.u and y.at == "alive" then back = y.u - d.u break end end
        P.toasts[#P.toasts + 1] = { u = d.u, death = d, back = back }
    end
    table.sort(P.toasts, function(a, b) return a.u < b.u end)
    -- the lead changing hands (from the score reads)
    local lead
    for _, s in ipairs(P.score) do
        local l = s[1] > s[2] and side or s[2] > s[1] and P.foe or lead
        if l and lead and l ~= lead then P.lines[#P.lines + 1] = { u = s.u, k = "lead", s = l } end
        lead = l
    end
    table.sort(P.lines, function(a, b) return a.u < b.u end)
    P.won = m.res == "won" or nil
    P.lost = m.res == "lost" or nil
    return P
end

-- Every base at u: owner, contesting side and since when, last flash.
function BR.BasesAt(P, u)
    local s = {}
    for _, p in ipairs(Battle.PLACES[P.bg]) do s[p.key] = { flash = -99 } end
    for _, e in ipairs(P.ev) do
        if e.u > u then break end
        local b = s[e.b]
        if e.k == "a" then b.cont, b.ct = e.s, e.u
        elseif e.k == "d" then b.cont, b.ct, b.flash = nil, nil, e.u
        else b.own, b.cont, b.ct, b.flash = e.s, nil, nil, e.u end
    end
    return s
end

-- The score at u: yours, theirs, eased between the 5 s reads.
function BR.ScoreAt(P, u)
    local prev = { u = 0, 0, 0 }
    for _, s in ipairs(P.score) do
        if s.u >= u then
            local f = s.u > prev.u and (u - prev.u) / (s.u - prev.u) or 1
            f = min(1, max(0, f))
            return prev[1] + (s[1] - prev[1]) * f, prev[2] + (s[2] - prev[2]) * f
        end
        prev = s
    end
    return prev[1], prev[2]
end

local function PlaceXY(P, key)
    local x, y = Battle.PlaceAt(P.bg, key)
    return x, y
end

-- Where your arrow is at u: x, y (fractions), and how: "base", "road",
-- or nil when you're dead.
function BR.YouAt(P, u)
    local i
    for k, y in ipairs(P.you) do if y.u <= u then i = k else break end end
    local st = START[P.bg] and START[P.bg][P.side]
    if not i then return st and st[1], st and st[2], "road" end
    local cur = P.you[i]
    if cur.at == "dead" then return nil end
    local function Spot(y)
        if not y then return end
        if y.at == "dead" then return y.d.x, y.d.y end
        if y.at ~= "-" and y.at ~= "alive" then return PlaceXY(P, y.at) end
    end
    local x, y = Spot(cur)
    if x then return x, y, "base" end
    -- between the bases (or just risen): from the last spot to the next
    local ax, ay, ta = nil, nil, cur.u
    for k = i, 1, -1 do
        local px, py = Spot(P.you[k])
        if px then ax, ay, ta = px, py, P.you[k].u break end
        if P.you[k].at == "alive" then break end   -- the graveyard's spot isn't known
    end
    local bx, by, tb
    for k = i + 1, #P.you do
        local px, py = Spot(P.you[k])
        if px then bx, by, tb = px, py, P.you[k].u break end
    end
    if not ax and st then ax, ay = st[1], st[2] end
    if not ax then ax, ay = bx, by end
    if not bx then return ax, ay, "road" end
    if not ax then return bx, by, "road" end
    local f = tb > ta and min(1, max(0, (u - ta) / (tb - ta))) or 1
    return ax + (bx - ax) * f, ay + (by - ay) * f, "road", ax, ay
end

-- The toast showing at u (the newest within its hold), if any.
function BR.ToastAt(P, u, rate)
    local hold = BR.HOLD * BR.SLOW * (rate or 1)
    local t
    for _, x in ipairs(P.toasts) do
        if x.u <= u and u - x.u < hold then t = x elseif x.u > u then break end
    end
    return t, t and (u - t.u) / hold
end

local function BaseName(bg, key)
    local p = Battle.PlaceBy(bg, "key", key)
    return p and p.name or key
end

-- A toast's three lines: kicker, title, sub.
function BR.ToastText(P, t)
    if t.death then
        local where = t.death.b and t.death.b ~= "-" and ("at the " .. BaseName(P.bg, t.death.b)) or "between the bases"
        return "YOU FELL", where, t.back and ("back in the fight %d s later"):format(floor(t.back + 0.5)) or nil
    end
    local e = t.e
    local name = BaseName(P.bg, e.b)
    if e.held then return "YOUR BANNER HELD", name, ("the %s is the %s's"):format(name, P.side) end
    if e.k == "a" then return "YOU ASSAULTED", name, ("it turns in %d s unless they defend it"):format(Battle.TURN) end
    local at
    for _, x in ipairs(P.ev) do if x.b == e.b and x.k == "a" and x.u <= e.u then at = x.u end end
    local spare = at and floor(Battle.TURN - (e.u - at) + 0.5)
    return "YOU DEFENDED", name, spare and spare >= 0 and ("saved with %d s to spare"):format(spare) or nil
end

-- The line at the top at u (others' takes, the lead, near victory), if any.
function BR.LineAt(P, u, rate)
    local t
    for _, x in ipairs(P.lines) do
        local hold = (x.k == "t" and BR.LINE or 2.6) * (rate or 1)
        if x.u <= u and u - x.u < hold then t = x elseif x.u > u then break end
    end
    if not t then return end
    local who = t.s == "Alliance" and "THE ALLIANCE" or "THE HORDE"
    if t.k == "t" then return t, who .. " TAKES THE " .. BaseName(P.bg, t.b):upper() end
    if t.k == "lead" then return t, who .. " TAKES THE LEAD" end
    return t, who .. " IS NEAR VICTORY"
end

---------------------------------------------------------------------------
-- The frame
---------------------------------------------------------------------------

local root, V
local function Host() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) end

local function Tex(parent, layer, sub, path)
    local t = parent:CreateTexture(nil, layer or "ARTWORK", nil, sub or 0)
    if path then t:SetTexture(path) end
    return t
end
local function Font(parent, size, flags, layer)
    local f = parent:CreateFontString(nil, layer or "OVERLAY")
    f:SetFont(FRIZ, size, flags or "OUTLINE")
    return f
end
local function At(region, x, y, w, h)
    region:ClearAllPoints()
    region:SetPoint("CENTER", V.stage, "TOPLEFT", x * W, -y * H)
    if w then region:SetSize(w, h or w) end
end

local function Tip(f, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

local function BuildSeal(stage, p)
    local s = CreateFrame("Frame", nil, stage)
    s:SetSize(64, 64)
    s.key = p.key
    s.shadow = Tex(s, "BACKGROUND", 0, DOT)
    s.shadow:SetVertexColor(0.08, 0.05, 0.02, 0.8)
    s.shadow:SetSize(42, 42)
    s.shadow:SetPoint("CENTER")
    -- a gold rim: a gold disc a little wider than the side's
    s.rim = Tex(s, "BORDER", 0, DOT)
    s.rim:SetVertexColor(0.90, 0.74, 0.38, 1)
    s.rim:SetSize(40, 40)
    s.rim:SetPoint("CENTER")
    s.disc = Tex(s, "BORDER", 1, DOT)
    s.disc:SetSize(35, 35)
    s.disc:SetPoint("CENTER")
    -- the game's own symbol for the base, in the state it was in
    s.icon = Tex(s, "ARTWORK", 1, POI)
    s.icon:SetSize(24, 24)
    s.icon:SetPoint("CENTER")
    s.flash = Tex(s, "OVERLAY", 0, ART .. "hud\\ring")
    s.flash:SetPoint("CENTER")
    s.flash:Hide()
    s.beads = {}
    for i = 1, BR.BEADS do
        local a = (i - 0.5) / BR.BEADS * 2 * math.pi
        local b = Tex(s, "OVERLAY", 1, DOT)
        b:SetSize(6, 6)
        b:SetPoint("CENTER", s, "CENTER", 27 * math.sin(a), 27 * math.cos(a))
        s.beads[i] = b
    end
    s.left = Font(s, 12, "OUTLINE")
    s.left:SetPoint("RIGHT", s, "CENTER", -33, 14)
    s.name = Font(s, 13, "OUTLINE")
    s.name:SetPoint("TOP", s, "CENTER", 0, -24)
    s.name:SetText(p.name)
    s.name:SetTextColor(1, 0.95, 0.82, 1)
    return s
end

local function BuildToast(stage, L)
    local t = CreateFrame("Frame", nil, stage)
    t:SetFrameLevel(L + 20)
    t:SetSize(340, 70)
    t.bg = Tex(t, "BACKGROUND")
    t.bg:SetAllPoints(t)
    t.bg:SetColorTexture(0.06, 0.055, 0.086, 0.92)
    t.edges = {}
    for i, pt in ipairs({ { "TOPLEFT", "TOPRIGHT" }, { "BOTTOMLEFT", "BOTTOMRIGHT" }, { "TOPLEFT", "BOTTOMLEFT" }, { "TOPRIGHT", "BOTTOMRIGHT" } }) do
        local e = Tex(t, "BORDER")
        e:SetPoint(pt[1], t, pt[1])
        e:SetPoint(pt[2], t, pt[2])
        if i <= 2 then e:SetHeight(2) else e:SetWidth(2) end
        t.edges[i] = e
    end
    t.kicker = Font(t, 11, "")
    t.kicker:SetPoint("TOPLEFT", t, "TOPLEFT", 16, -9)
    t.title = Font(t, 19, "")
    t.title:SetPoint("TOPLEFT", t, "TOPLEFT", 16, -25)
    t.sub = Font(t, 12, "")
    t.sub:SetPoint("TOPLEFT", t, "TOPLEFT", 16, -50)
    t.sub:SetTextColor(0.84, 0.82, 0.75, 1)
    t:Hide()
    return t
end

local function BuildPanel(stage, L)
    local p = CreateFrame("Frame", nil, stage)
    p:SetFrameLevel(L + 15)
    p:SetSize(210, 150)
    p:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT", 16, BAR + 12)
    local bg = Tex(p, "BACKGROUND")
    bg:SetAllPoints(p)
    bg:SetColorTexture(0.07, 0.047, 0.024, 0.84)
    p.mine = Font(p, 24, "OUTLINE")
    p.mine:SetPoint("TOP", p, "TOPLEFT", 158, -12)
    p.theirs = Font(p, 24, "OUTLINE")
    p.theirs:SetPoint("TOP", p, "TOPLEFT", 52, -12)
    p.mineL = Font(p, 11, "")
    p.mineL:SetPoint("TOP", p, "TOPLEFT", 158, -42)
    p.theirsL = Font(p, 11, "")
    p.theirsL:SetPoint("TOP", p, "TOPLEFT", 52, -42)
    for _, f in ipairs({ p.mineL, p.theirsL }) do f:SetTextColor(0.85, 0.81, 0.71, 1) end
    p.bars = {}
    for i = 1, 2 do
        local tr = Tex(p, "BORDER")
        tr:SetColorTexture(0.16, 0.13, 0.09, 1)
        tr:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -62 - (i - 1) * 9)
        tr:SetSize(186, 5)
        local fill = Tex(p, "ARTWORK")
        fill:SetPoint("TOPLEFT", tr, "TOPLEFT")
        fill:SetHeight(5)
        p.bars[i] = fill
    end
    p.rows = {}
    for i = 1, 3 do
        local l, r = Font(p, 13, ""), Font(p, 13, "")
        l:SetPoint("TOPLEFT", p, "TOPLEFT", 12, -86 - (i - 1) * 20)
        r:SetPoint("TOPRIGHT", p, "TOPRIGHT", -12, -86 - (i - 1) * 20)
        l:SetTextColor(0.94, 0.89, 0.76, 1)
        r:SetTextColor(0.94, 0.89, 0.76, 1)
        p.rows[i] = { l, r }
    end
    return p
end

local function BuildBar(stage, L)
    local bar = CreateFrame("Frame", nil, stage)
    bar:SetFrameLevel(L + 30)
    bar:SetSize(W, BAR)
    bar:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT")
    bar:EnableMouse(true)
    local bg = Tex(bar, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.1, 0.078, 0.05, 0.94)
    local edge = Tex(bar, "BORDER")
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT")
    edge:SetPoint("TOPRIGHT", bar, "TOPRIGHT")
    edge:SetHeight(2)
    edge:SetColorTexture(0.435, 0.341, 0.188, 1)

    local play = CreateFrame("Button", nil, bar)
    play:SetSize(30, 30)
    play:SetPoint("LEFT", bar, "LEFT", 8, 0)
    play.tri = Tex(play, "ARTWORK", 0, ART .. "replay\\play")
    play.tri:SetSize(26, 26)
    play.tri:SetPoint("CENTER", play, "CENTER", 2, 0)
    play.bars = {}
    for i = 1, 2 do
        local t = Tex(play, "ARTWORK")
        t:SetColorTexture(1, 0.82, 0, 1)
        t:SetSize(6, 18)
        t:SetPoint("CENTER", play, "CENTER", i == 1 and -5 or 5, 0)
        play.bars[i] = t
    end
    play:SetScript("OnClick", function() BR.Toggle() end)
    Tip(play, "Play or pause")
    V.play = play

    -- the timeline: your deeds (gold), your deaths (bone), who led (the strip)
    local LX, LW = 52, W - 52 - 330
    V.LX, V.LW = LX, LW
    local line = CreateFrame("Frame", nil, bar)
    line:SetPoint("LEFT", bar, "LEFT", LX, 0)
    line:SetSize(LW, 40)
    line:EnableMouse(true)
    V.line = line
    local track = Tex(line, "BACKGROUND")
    track:SetColorTexture(0.047, 0.031, 0.02, 1)
    track:SetPoint("TOPLEFT", line, "TOPLEFT", 7, -15)
    track:SetSize(LW - 14, 6)
    V.fill = Tex(line, "BORDER")
    V.fill:SetColorTexture(0.64, 0.16, 0.11, 1)
    V.fill:SetPoint("TOPLEFT", line, "TOPLEFT", 7, -15)
    V.fill:SetHeight(6)
    V.knob = Tex(line, "OVERLAY", 1, C.TEX_STEP)
    V.knob:SetVertexColor(1, 0.82, 0, 1)
    V.knob:SetSize(13, 13)
    V.lead, V.marks = {}, {}
    line:SetScript("OnMouseDown", function()
        local x = GetCursorPosition() / line:GetEffectiveScale() - line:GetLeft()
        BR.Seek((x - 7) / (LW - 14) * (BR.P and BR.P.len or 0))
        V.drag = true
    end)
    line:SetScript("OnMouseUp", function() V.drag = false end)
    Tip(line, "Drag to any moment")

    local right = W - 330 + 8
    V.clock = Font(bar, 14, "OUTLINE")
    V.clock:SetPoint("LEFT", bar, "LEFT", right, 0)
    V.clock:SetTextColor(1, 1, 1, 1)

    local speed = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    speed:SetSize(46, 24)
    speed:SetPoint("LEFT", bar, "LEFT", right + 100, 0)
    speed:SetScript("OnClick", function()
        BR.speed = SPEEDS[BR.speed] or 1
        speed:SetText(("%gx"):format(BR.speed))
    end)
    Tip(speed, "Speed")
    V.speed = speed

    local mine = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    mine:SetSize(24, 24)
    mine:SetPoint("LEFT", bar, "LEFT", right + 156, 0)
    local label = mine.Text or mine:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetFontObject("GameFontNormalSmall")
    label:ClearAllPoints()
    label:SetPoint("LEFT", mine, "RIGHT", 0, 1)
    label:SetText("Only mine")
    mine:SetScript("OnClick", function(self) BR.onlyMine = self:GetChecked() and true or false end)
    Tip(mine, "Show only what you did; hide the other takes and the lead")
    V.mine = mine

    local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    close:SetScript("OnClick", function() BR.Close() end)
    V.close = close
end

local function Setup()
    if root then return true end
    local host = Host()
    if not host then return false end
    local L = host:GetFrameLevel() + 3010
    V = {}
    root = CreateFrame("Frame", "WarpathBattleReplay", host)
    root:SetAllPoints(host)
    root:SetFrameStrata("HIGH")
    root:SetFrameLevel(L)
    if root.SetClipsChildren then root:SetClipsChildren(true) end
    root:EnableMouse(true)
    if root.EnableMouseWheel then root:EnableMouseWheel(true) end
    root:SetScript("OnMouseWheel", function() end)
    root:SetScript("OnMouseDown", function() BR.Toggle() end)
    local bg = Tex(root, "BACKGROUND")
    bg:SetAllPoints(root)
    bg:SetColorTexture(0.1, 0.078, 0.05, 1)
    local stage = CreateFrame("Frame", nil, root)
    stage:SetSize(W, H)
    stage:SetPoint("TOPLEFT", root, "TOPLEFT")
    stage:SetFrameLevel(L + 1)
    V.stage = stage
    V.tiles = {}
    for i = 1, 12 do V.tiles[i] = Tex(stage, "BACKGROUND", 1) end
    V.seals = {}
    for _, p in ipairs(Battle.PLACES.AB) do
        local s = BuildSeal(stage, p)
        s:SetFrameLevel(L + 5)
        V.seals[p.key] = s
    end
    -- your trail between bases: dots, dimmed
    V.trail = {}
    for i = 1, 24 do
        local d = Tex(stage, "ARTWORK", 3, DOT)
        d:SetSize(4, 4)
        d:SetVertexColor(1, 0.82, 0.31, 0.55)
        V.trail[i] = d
    end
    V.skulls = {}
    local over = CreateFrame("Frame", nil, stage)
    over:SetAllPoints(stage)
    over:SetFrameLevel(L + 8)
    V.over = over
    V.arrow = Tex(over, "OVERLAY", 2, ART .. "replay\\arrow")
    V.arrow:SetSize(26, 26)
    V.arrow:SetRotation(math.pi / 2)   -- pointing up: no heading is known inside
    V.panel = BuildPanel(stage, L)
    V.toast = BuildToast(stage, L)
    V.line1 = Font(over, 22, "THICKOUTLINE")
    V.line1:SetPoint("TOP", stage, "TOP", 0, -52)
    -- the end
    local fin = CreateFrame("Frame", nil, stage)
    fin:SetAllPoints(stage)
    fin:SetFrameLevel(L + 25)
    fin.dark = Tex(fin, "BACKGROUND")
    fin.dark:SetAllPoints(fin)
    fin.dark:SetColorTexture(0.03, 0.02, 0.01, 0.5)
    -- a band behind the words, so they never read over a seal's name
    fin.band = Tex(fin, "BORDER")
    fin.band:SetColorTexture(0.03, 0.02, 0.01, 0.88)
    fin.band:SetPoint("LEFT", stage, "LEFT", 0, 6)
    fin.band:SetPoint("RIGHT", stage, "RIGHT", 0, 6)
    fin.band:SetHeight(200)
    fin.big = Font(fin, 56, "THICKOUTLINE")
    fin.big:SetPoint("CENTER", stage, "CENTER", 0, 70)
    fin.score = Font(fin, 28, "THICKOUTLINE")
    fin.score:SetPoint("CENTER", stage, "CENTER", 0, 16)
    fin.l1 = Font(fin, 14, "THICKOUTLINE")
    fin.l1:SetPoint("CENTER", stage, "CENTER", 0, -14)
    fin.l2 = Font(fin, 14, "THICKOUTLINE")
    fin.l2:SetPoint("CENTER", stage, "CENTER", 0, -40)
    fin.l3 = Font(fin, 14, "THICKOUTLINE")
    fin.l3:SetPoint("CENTER", stage, "CENTER", 0, -62)
    fin.l1:SetTextColor(0.91, 0.86, 0.75, 1)
    fin.l2:SetTextColor(0.95, 0.89, 0.72, 1)
    fin.l3:SetTextColor(0.95, 0.89, 0.72, 1)
    fin:Hide()
    V.fin = fin
    BuildBar(stage, L)
    root:SetScript("OnUpdate", function(_, dt) BR.Tick(dt) end)
    root:Hide()
    BR.root = root
    return true
end

-- The map: the battleground's own art, 4 x 3 tiles of 256 over 1002 x 668.
local function LayMap(map)
    local files = C_Map.GetMapArtLayerTextures and C_Map.GetMapArtLayerTextures(map, 1)
    for i, t in ipairs(V.tiles) do
        local f = files and files[i]
        if f then
            local c, r = (i - 1) % 4, floor((i - 1) / 4)
            t:SetTexture(f)
            t:ClearAllPoints()
            t:SetPoint("TOPLEFT", V.stage, "TOPLEFT", c * 256, -r * 256)
            local w, h = min(256, W - c * 256), min(256, H - r * 256)
            if w > 0 and h > 0 then
                t:SetSize(w, h)
                t:SetTexCoord(0, w / 256, 0, h / 256)
                t:Show()
            else t:Hide() end
        else t:Hide() end
    end
end

local function Fit()
    local host = Host()
    local hw, hh = host:GetSize()
    if hw and hh and hw > 0 and hh > 0 then V.stage:SetScale(min(hw / W, hh / H)) end
end

-- the bar's fixed marks for this match
local function LayMarks(P)
    for _, t in ipairs(V.marks) do t:Hide() end
    local n = 0
    local function Mark(u, r, g, b, w, h, y)
        n = n + 1
        local t = V.marks[n] or Tex(V.line, "ARTWORK", 2)
        V.marks[n] = t
        t:SetColorTexture(r, g, b, 1)
        t:SetSize(w, h)
        t:ClearAllPoints()
        t:SetPoint("CENTER", V.line, "TOPLEFT", 7 + (V.LW - 14) * min(1, u / P.len), y)
        t:Show()
        return t
    end
    for _, x in ipairs(P.toasts) do
        if x.death then
            local t = Mark(x.u, 0.94, 0.9, 0.82, 6, 6, -7)
            t:SetTexture(DOT)
            t:SetVertexColor(0.94, 0.9, 0.82, 1)
        else
            Mark(x.u, GOLD[1], GOLD[2], GOLD[3], 3, 14, -18)
        end
    end
    -- who led, under the line: 104 short pieces
    local N = 104
    for i = 1, N do
        local t = V.lead[i] or Tex(V.line, "BACKGROUND", 1)
        V.lead[i] = t
        local a, b = BR.ScoreAt(P, (i - 0.5) / N * P.len)
        local c = a > b and COL[P.side] or b > a and COL[P.foe] or COL.none
        t:SetColorTexture(c[1], c[2], c[3], 0.8)
        local w = (V.LW - 14) / N
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", V.line, "TOPLEFT", 7 + (i - 1) * w, -24)
        t:SetSize(w + 0.5, 4)
        t:Show()
    end
end

local function Fmt(n)
    n = floor(n + 0.5)
    local s = tostring(n)
    while true do
        local k
        s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
        if k == 0 then return s end
    end
end
BR.Fmt = Fmt

local function Plural(n, one, many) return ("%d %s"):format(n, n == 1 and one or many) end

---------------------------------------------------------------------------
-- Drawing one moment
---------------------------------------------------------------------------

local STATE = { none = 0, Alliance = { a = 1, h = 2 }, Horde = { a = 3, h = 4 } }
local function DrawSeal(P, s, st, u)
    local x, y = PlaceXY(P, s.key)
    At(s, x, y)
    local own = st.own and COL[st.own] or COL.none
    s.disc:SetVertexColor(own[1] * 0.75, own[2] * 0.75, own[3] * 0.75, 1)
    -- the symbol: the game's landmark for that base in that state
    local base = Battle.POI[P.bg] and Battle.POI[P.bg][s.key]
    if base then
        local off = st.cont and STATE[st.cont].a or st.own and STATE[st.own].h or 0
        s.icon:SetTexCoord(ns.ChronBattle.POICoords(base + off))
        s.icon:Show()
    else
        s.icon:Hide()
    end
    if st.cont then
        local f = min(1, (u - st.ct) / Battle.TURN)
        local c = COL[st.cont]
        local lit = floor(f * BR.BEADS + 0.5)
        for i, b in ipairs(s.beads) do
            if i <= lit then b:SetVertexColor(c[1], c[2], c[3], 1) else b:SetVertexColor(0.1, 0.07, 0.04, 0.55) end
            b:Show()
        end
        s.left:SetText(tostring(max(0, math.ceil(Battle.TURN - (u - st.ct) - 1e-6))))
        s.left:Show()
    else
        for _, b in ipairs(s.beads) do b:Hide() end
        s.left:Hide()
    end
    -- a flash when it turns or is saved: a ring that grows and fades
    local fa = (u - st.flash) / (BR.rate or 1)
    if fa >= 0 and fa < 1.6 then
        local f = fa / 1.6
        local c = st.own and COL[st.own] or { 1, 1, 1 }
        s.flash:SetSize(46 + 68 * f, 46 + 68 * f)
        s.flash:SetVertexColor(c[1], c[2], c[3], 1 - f)
        s.flash:Show()
    else
        s.flash:Hide()
    end
end

local function Edge(t, c)
    for _, e in ipairs(t.edges) do e:SetColorTexture(c[1], c[2], c[3], 1) end
end

function BR.Draw(u)
    local P = BR.P
    if not (P and V) then return end
    local rate = BR.rate or 1
    local bases = BR.BasesAt(P, u)
    -- the end card's ground: the seals and their names fade nearly away under it
    local gone = u >= P.len and min(1, (u - P.len) / rate / 1.5) or 0
    for key, s in pairs(V.seals) do
        DrawSeal(P, s, bases[key], u)
        s:SetAlpha(1 - 0.9 * gone)
    end
    -- skulls where you fell
    local n = 0
    for _, d in ipairs(P.deaths) do
        if d.u <= u and d.x then
            n = n + 1
            local t = V.skulls[n] or Tex(V.over, "OVERLAY", 1, SKULL)
            V.skulls[n] = t
            local age = (u - d.u) / rate
            local sz = 18 * (age < 1.2 and 1 + 0.6 * (1 - age / 1.2) or 1)
            -- clear of a seal it fell beside: pushed out to 30 px from its middle
            local x, y = d.x, d.y
            for key in pairs(V.seals) do
                local sx, sy = PlaceXY(P, key)
                local dx, dy = (x - sx) * W, (y - sy) * H
                local r = math.sqrt(dx * dx + dy * dy)
                -- (the contest ring's beads reach 30 px; a 9 px skull 4 px clear of them: 43)
                if r < 43 then
                    if r < 1 then dx, dy, r = 1, -1, math.sqrt(2) end
                    x, y = sx + dx / r * 43 / W, sy + dy / r * 43 / H
                end
            end
            At(t, x, y, sz, sz)
            t:Show()
        end
    end
    for i = n + 1, #V.skulls do V.skulls[i]:Hide() end
    -- you
    local x, y, how, fx, fy = BR.YouAt(P, u)
    for _, d in ipairs(V.trail) do d:Hide() end
    if x then
        if how == "base" then
            At(V.arrow, x + 24 / W, y - 26 / H, 26, 26)
            V.arrow:SetAlpha(1)
        else
            At(V.arrow, x, y, 24, 24)
            V.arrow:SetAlpha(0.6)
            if fx then
                local dx, dy = (x - fx) * W, (y - fy) * H
                local k = min(#V.trail, floor(math.sqrt(dx * dx + dy * dy) / 9))
                for i = 1, k do
                    local f = i / (k + 1)
                    At(V.trail[i], fx + (x - fx) * f, fy + (y - fy) * f)
                    V.trail[i]:Show()
                end
            end
        end
        V.arrow:Show()
    else
        V.arrow:Hide()
    end
    -- the panel
    local pn = V.panel
    -- the Alliance on the left, as the game's score widget has it
    local mine, theirs = BR.ScoreAt(P, u)
    local sc = { [P.side] = mine, [P.foe] = theirs }
    pn.mine:SetText(Fmt(sc.Horde))
    pn.mine:SetTextColor(INK.Horde[1], INK.Horde[2], INK.Horde[3], 1)
    pn.theirs:SetText(Fmt(sc.Alliance))
    pn.theirs:SetTextColor(INK.Alliance[1], INK.Alliance[2], INK.Alliance[3], 1)
    pn.mineL:SetText(P.side == "Horde" and "Horde \194\183 you" or "Horde")
    pn.theirsL:SetText(P.side == "Alliance" and "Alliance \194\183 you" or "Alliance")
    local top = 2000
    for i, v in ipairs({ sc.Alliance, sc.Horde }) do
        local c = i == 1 and COL.Alliance or COL.Horde
        pn.bars[i]:SetColorTexture(c[1], c[2], c[3], 1)
        pn.bars[i]:SetWidth(max(0.5, 186 * min(1, v / top)))
    end
    local nA, nH = 0, 0
    for _, b in pairs(bases) do
        if b.own == "Alliance" then nA = nA + 1 elseif b.own == "Horde" then nH = nH + 1 end
    end
    local na, nd, nf = 0, 0, 0
    for _, e in ipairs(P.ev) do
        if e.u > u then break end
        if e.me and e.k == "a" then na = na + 1 elseif e.me and e.k == "d" then nd = nd + 1 end
    end
    for _, d in ipairs(P.deaths) do if d.u <= u then nf = nf + 1 end end
    pn.rows[1][1]:SetText("Bases held")
    pn.rows[1][2]:SetText(("%d \226\128\147 %d"):format(nA, nH))
    pn.rows[2][1]:SetText("You")
    pn.rows[2][2]:SetText(Plural(na, "assault", "assaults") .. " \194\183 " .. Plural(nd, "defend", "defends"))
    pn.rows[3][1]:SetText("Deaths")
    pn.rows[3][2]:SetText(tostring(nf))
    -- your toast
    local t, age = BR.ToastAt(P, u, rate)
    local to = V.toast
    if t then
        local k, ti, sub = BR.ToastText(P, t)
        local c = t.death and { 0.62, 0.62, 0.62 } or GOLD
        Edge(to, c)
        to.kicker:SetText(k)
        to.kicker:SetTextColor(c[1], c[2], c[3], 1)
        to.title:SetText(ti)
        if t.death then to.title:SetTextColor(1, 0.42, 0.37, 1) else to.title:SetTextColor(1, 1, 1, 1) end
        to.sub:SetText(sub or "")
        to:ClearAllPoints()
        to:SetPoint("BOTTOM", V.stage, "BOTTOM", 0, BAR + 6)
        to:SetAlpha(age < 0.08 and age / 0.08 or age > 0.85 and (1 - age) / 0.15 or 1)
        to:Show()
    else
        to:Hide()
    end
    -- the line at the top
    local line, txt = nil, nil
    if not BR.onlyMine and u < P.len then line, txt = BR.LineAt(P, u, rate) end
    if line then
        local c = INK[line.s]
        V.line1:SetFont(FRIZ, line.k == "t" and 22 or 30, "THICKOUTLINE")
        V.line1:SetText(txt)
        V.line1:SetTextColor(c[1], c[2], c[3], 1)
        local hold = (line.k == "t" and BR.LINE or 2.6) * rate
        local f = (u - line.u) / hold
        V.line1:SetAlpha(f < 0.1 and f / 0.1 or f > 0.8 and (1 - f) / 0.2 or 1)
        V.line1:Show()
    else
        V.line1:Hide()
    end
    -- the end
    local fin = V.fin
    if u >= P.len then
        local f = min(1, (u - P.len) / rate / 1.5)
        fin:SetAlpha(f)
        local m = P.m
        fin.big:SetText(P.won and "VICTORY" or P.lost and "DEFEAT" or "THE MATCH ENDS")
        if P.won then fin.big:SetTextColor(1, 0.82, 0.29, 1) else fin.big:SetTextColor(1, 0.35, 0.28, 1) end
        local a, b = BR.ScoreAt(P, P.len)
        fin.score:SetText(("%s \226\128\147 %s"):format(Fmt(a), Fmt(b)))
        fin.l1:SetText(("%s \226\128\147 %s \194\183 %s from the gates"):format(P.side, P.foe, Clock(P.len)))
        local bits = {}
        if m.kb then bits[#bits + 1] = Plural(m.kb, "killing blow", "killing blows") end
        if m.d then bits[#bits + 1] = Plural(m.d, "death", "deaths") end
        if m.hk then bits[#bits + 1] = Plural(m.hk, "honour kill", "honour kills") end
        if m.dmg then bits[#bits + 1] = Fmt(m.dmg) .. " damage" end
        if m.heal then bits[#bits + 1] = Fmt(m.heal) .. " healing" end
        if m.honor then bits[#bits + 1] = Fmt(m.honor) .. " honour" end
        fin.l2:SetText(table.concat(bits, " \194\183 "))
        local held = 0
        for _, x in ipairs(P.toasts) do if x.e and x.e.held then held = held + 1 end end
        fin.l3:SetText(("Bases: %d assaulted, %d defended \194\183 your banners held %s"):format(na, nd,
            held == 1 and "once" or held .. " times"))
        fin:Show()
    else
        fin:Hide()
    end
    -- the bar
    local lw = V.LW - 14
    local f = min(1, u / P.len)
    V.fill:SetWidth(max(0.5, lw * f))
    V.knob:ClearAllPoints()
    V.knob:SetPoint("CENTER", V.line, "TOPLEFT", 7 + lw * f, -18)
    V.clock:SetText(Clock(min(u, P.len)) .. " / " .. Clock(P.len))
    V.play.tri:SetShown(not BR.playing)
    for _, b in ipairs(V.play.bars) do b:SetShown(BR.playing and true or false) end
end

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------

function BR.Tick(dt)
    local P = BR.P
    if not (BR.active and P) then return end
    if BR.playing then
        BR.real = (BR.real or 0) + dt
        local r = BR.rate * (BR.speed or 1)
        if BR.real < (BR.slowUntil or -1) then r = r * BR.SLOW end
        local prev = BR.u
        BR.u = min(P.len + BR.rate * 6, BR.u + dt * r)
        for _, x in ipairs(P.toasts) do
            if x.u > prev and x.u <= BR.u then BR.slowUntil = BR.real + BR.HOLD end
        end
        if BR.u >= P.len + BR.rate * 6 then BR.playing = false end
    end
    BR.Draw(BR.u)
end

function BR.Toggle()
    if not BR.active then return end
    if BR.u >= BR.P.len then BR.Seek(0) BR.playing = true return end
    BR.playing = not BR.playing
end

function BR.Seek(u)
    if not BR.active then return end
    BR.u = max(0, min(BR.P.len, u or 0))
    BR.slowUntil = -1
    BR.Draw(BR.u)
end

local hooked
local function Hook()
    if hooked or not WorldMapFrame then return end
    hooked = true
    WorldMapFrame:HookScript("OnHide", function() BR.Stop() end)
end

-- Play match m (BG.PlayMatch). Opens the map window over the book.
function BR.Play(m)
    local P, why = BR.Plan(m)
    if not P then ns.Print(why) return end
    if not WorldMapFrame:IsShown() then
        if InCombatLockdown() then ns.Print("open your map first; I can't do that for you in combat.") return end
        ToggleWorldMap()
    end
    if ns.Replay and ns.Replay.active and ns.Replay.Stop then ns.Replay.Stop() end
    if ns.Chronicle and ns.Chronicle.Hide then
        BR.fromBook = ns.Chronicle.Shown and ns.Chronicle.Shown() and true or false
        ns.Chronicle.Hide()
    end
    if not Setup() then return end
    Hook()
    BR.P, BR.m = P, m
    BR.rate = P.len / BR.REAL
    BR.speed = BR.speed or 1
    BR.u, BR.real, BR.slowUntil = 0, 0, -1
    BR.active, BR.playing = true, true
    V.speed:SetText(("%gx"):format(BR.speed))
    V.mine:SetChecked(BR.onlyMine and true or false)
    LayMap(P.map)
    Fit()
    LayMarks(P)
    root:Show()
    BR.Draw(0)
    return true
end

-- Gone at once (the map closed or changed, combat): nothing to undo.
function BR.Stop()
    if not BR.active then return end
    BR.active, BR.playing = false, false
    if root then root:Hide() end
end

-- The close button: back to the book on the same match, as it was.
function BR.Close()
    if not BR.active then return end
    local m, back = BR.m, BR.fromBook
    BR.Stop()
    if back and not InCombatLockdown() then
        if WorldMapFrame:IsShown() then ToggleWorldMap() end
        if ns.Chronicle and ns.Chronicle.Open then
            ns.Chronicle.Open(nil, "battlegrounds")
            if ns.ChronBattle and ns.ChronBattle.OpenMatch then ns.ChronBattle.OpenMatch(m) end
        end
    end
end

-- The Arathi page's Replay button (ChronBattleAB.lua) plays through this.
if ns.ChronBattle then ns.ChronBattle.PlayMatch = BR.Play end
