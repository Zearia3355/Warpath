-- Warpath: Film
-- Your film (docs/how-it-works.md, "Your film"): your character's whole life in
-- a few minutes, in the map window. This file is the player: starting it, its
-- clock, the bar at the foot. FilmPick.lua chooses the scenes, FilmPlan.lua
-- lays them out, FilmDraw.lua and FilmEnd.lua draw them, FilmSound.lua plays
-- them; the window and the map under it are the replay's (Replay.R.Lend).
local ADDON, ns = ...
local W, R, D, Plan, Snd = ns.Film, ns.Replay, ns.ReplayDraw, ns.ReplayPlan, ns.FilmSound
local Print = ns.Print
local min, max, floor, abs = math.min, math.max, math.floor, math.abs
local Ease, Clamp, Mix = Plan.Ease, Plan.Clamp, Plan.Mix
local WW, TALL = D.W, 668
local FADE = 0.35
local SPEEDS = { [1] = 1.5, [1.5] = 2, [2] = 0.5, [0.5] = 1 }

local db, cfg
ns.OnBind(function() db, cfg = ns.db, ns.cfg end)

local P = { rate = 1 } -- playing now: root, S, phase, playing, drag
W.player = P
local B = {}

---------------------------------------------------------------------------
-- The bar's buttons, over the lines FilmDraw.lua draws at the foot
---------------------------------------------------------------------------
local function Cursor() -- where the mouse is, in stage units
    local x, y = GetCursorPosition()
    local s = D.V.stage:GetEffectiveScale()
    local l, t = D.V.stage:GetLeft(), D.V.stage:GetTop()
    if not (x and s and l and t) then return end
    return x / s - l, t - y / s
end

local function Line(at, seek) -- a line you can drag along
    local f = CreateFrame("Frame", nil, B.frame)
    f:SetPoint("TOPLEFT", D.V.stage, "TOPLEFT", at[1] - 6, -624)
    f:SetSize(at[2] - at[1] + 12, 44)
    f:EnableMouse(true)
    f:SetScript("OnMouseDown", function() P.drag = seek end)
    f:SetScript("OnMouseUp", function() P.drag = nil end)
    R.Tip(f, "Drag to any moment")
end

local function BuildBar(stage, L)
    if B.frame then return end
    local bar = CreateFrame("Frame", nil, stage)
    bar:SetFrameLevel(L)
    bar:SetPoint("TOPLEFT", stage, "TOPLEFT", 0, -622)
    bar:SetSize(WW, 46)
    bar:EnableMouse(true)
    B.frame = bar
    local play = R.Button(bar, 30, 30, 8, "Play or pause")
    play.tri = play:CreateTexture(nil, "ARTWORK")
    play.tri:SetTexture(D.ART .. "play")
    play.tri:SetSize(26, 26)
    play.tri:SetPoint("CENTER", play, "CENTER", 2, 0)
    play.bars = {}
    for i = 1, 2 do
        local t = play:CreateTexture(nil, "ARTWORK")
        t:SetColorTexture(1, 0.82, 0, 1)
        t:SetSize(6, 18)
        t:SetPoint("CENTER", play, "CENTER", i == 1 and -5 or 5, 0)
        play.bars[i] = t
    end
    play:SetScript("OnClick", function() W.Toggle() end)
    B.play = play
    local function Along(at) return Clamp(((Cursor() or 0) - at[1]) / (at[2] - at[1]), 0, 1) end
    Line(W.LIFE, function() return W.When(Mix(P.S.t0, P.S.t1, Along(W.LIFE))) end)
    Line(W.FILMBAR, function() return W.AtClock(Along(W.FILMBAR) * W.Clock(P.S.len)) end)
    local speed = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    speed:SetSize(44, 24)
    speed:SetPoint("LEFT", bar, "LEFT", 796, 0)
    speed:SetScript("OnClick", function()
        P.rate = SPEEDS[P.rate] or 1
        speed:SetText(P.rate .. "x")
    end)
    speed:SetText("1x")
    R.Tip(speed, "Speed")
    B.speed = speed
    B.vol = R.Volume(bar, 846)
    local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    close:SetSize(26, 26)
    close:SetPoint("RIGHT", bar, "RIGHT", -5, 0)
    close:SetScript("OnClick", function() W.Close() end)
    -- the last page has no bar until the mouse comes down to it: its own way out
    local out = CreateFrame("Button", nil, stage, "UIPanelCloseButton")
    out:SetFrameLevel(L)
    out:SetSize(26, 26)
    out:SetPoint("TOPRIGHT", stage, "TOPRIGHT", -2, -2)
    out:SetScript("OnClick", function() W.Close() end)
    B.out = out
    -- a window of another shape gets black at its sides
    local edge = CreateFrame("Frame", nil, D.V.root)
    edge:SetAllPoints(D.V.root)
    edge:SetFrameLevel(L + 1)
    B.edge = {}
    for i = 1, 4 do
        B.edge[i] = edge:CreateTexture(nil, "ARTWORK")
        B.edge[i]:SetColorTexture(0.02, 0.015, 0.01, 1)
    end
    B.edges = edge
end

-- The stage is 1002 by 668; a window of another shape shows all of it, in the middle.
local function Layout()
    if not D.Layout() then return false end
    local V = D.V
    if abs(V.SH - TALL) < 1.5 then
        V.SH = TALL
        if P.moved then
            V.stage:ClearAllPoints()
            V.stage:SetPoint("TOPLEFT", V.root, "TOPLEFT")
            P.moved = false
        end
        B.edges:Hide()
        return true
    end
    local rw, rh = V.root:GetSize()
    local k = min(rw / WW, rh / TALL)
    local dx, dy = (rw - WW * k) / 2, (rh - TALL * k) / 2
    V.SH = TALL
    V.stage:SetScale(k)
    V.stage:SetSize(WW, TALL)
    V.world:SetSize(WW, TALL)
    V.stage:ClearAllPoints()
    V.stage:SetPoint("TOPLEFT", V.root, "TOPLEFT", dx / k, -dy / k)
    P.moved = true
    for i, e in ipairs(B.edge) do
        e:ClearAllPoints()
        if i == 1 then e:SetPoint("TOPLEFT") e:SetSize(max(0.01, dx), rh)
        elseif i == 2 then e:SetPoint("TOPRIGHT") e:SetSize(max(0.01, dx), rh)
        elseif i == 3 then e:SetPoint("TOPLEFT") e:SetSize(rw, max(0.01, dy))
        else e:SetPoint("BOTTOMLEFT") e:SetSize(rw, max(0.01, dy)) end
    end
    B.edges:Show()
    return true
end

---------------------------------------------------------------------------
-- What a scene needs, asked for a little before it: art loads in its own time
---------------------------------------------------------------------------
local function Warmup(S)
    local l, seen = {}, {}
    local function Add(u, what, id)
        local key = what .. tostring(id)
        if seen[key] then return end
        seen[key] = true
        l[#l + 1] = { max(0, u), what, id }
    end
    for _, s in ipairs(S.shots) do
        if s.kind == "stage" then
            for i, z in ipairs(s.many or { s.z }) do
                Add(s.u0 - 9 + i * 0.2, "land", z)
                Add(s.u0 - 6 + i * 0.2, "sheet", z)
            end
        elseif s.kind == "life" then
            local n = 0
            for _, p in ipairs(s.ev) do if p.kind == "land" then n = n + 1 Add(s.u0 - 16 + n * 0.25, "land", p.e.z) end end
        end
    end
    for _, e in ipairs(S.pins) do
        local place = e.kind == "run" and e.paint and ns.ReplayPlaces.BY[e.dg]
        if place then Add(e.u - 9, "paint", ns.ReplayPlaces.Painting(place)) end
    end
    table.sort(l, function(a, b) return a[1] < b[1] end)
    return l
end
local function Warm(u) -- one a tick
    local q = P.warm[1]
    if not q or q[1] > u then return end
    table.remove(P.warm, 1)
    if q[2] == "land" then W.WarmLand(q[3])
    elseif q[2] == "sheet" then D.Sheet(q[3])
    else
        B.warm = B.warm or D.V.stage:CreateTexture(nil, "BACKGROUND")
        B.warm:SetTexture(q[3])
        B.warm:Hide()
    end
end

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------
local FAR = { film = { z = 1452 } } -- the map from high up
local cam = {}

local function Draw()
    local u = W.t
    FAR.film.z = W.ZoneNow() or 1452
    cam.x, cam.y, cam.w = W.Cam(u)
    local x0, y0, k = D.Map(FAR, u, cam)
    local last = W.ShotAt(u).kind == "poster"
    local foot = true
    if last then -- the page has the whole window, until the mouse comes down to the bar
        local _, y = Cursor()
        foot = P.drag and true or (y and y > 612 and y < 680 and D.V.root:IsMouseOver()) or false
    end
    B.frame:SetShown(foot)
    B.out:SetShown(last)
    local s = W.Frame(x0, y0, k, foot)
    local going = P.playing and u < P.S.len
    if B.going ~= going then
        B.going = going
        B.play.tri:SetShown(not going)
        for _, t in ipairs(B.play.bars) do t:SetShown(going) end
    end
    return s
end

function W.Tick(_, dt)
    if not P.S or not Layout() then return end
    local real = dt or 0
    dt = min(real, 0.1)
    local clock = debugprofilestop and debugprofilestop() or 0
    P.a = P.a + dt
    if P.phase == "out" then
        D.V.root:SetAlpha(1 - Ease(P.a / FADE))
        if P.a >= FADE then return R.Finish() end
    else
        D.V.root:SetAlpha(Ease(P.a / FADE))
    end
    local v = W.Speed(W.t, P.rate) -- it runs between events and slows down for words (FilmPace.lua)
    if P.drag then W.t = P.drag()
    elseif P.playing then
        W.t = min(P.S.len, W.t + dt * v)
        if W.t >= P.S.len then P.playing = false end
    end
    Warm(W.t)
    local s = Draw()
    Snd.Tick(W.t, v, P.playing and not P.drag)
    if P.test then W.Test(s, real, debugprofilestop and debugprofilestop() - clock or 0) end
end

-- picture: the click was on the picture, not the button. On the last page
-- that does nothing: only the button starts it over.
function W.Toggle(picture)
    if not P.S or P.phase == "out" then return end
    if W.t >= P.S.len then
        if picture then return end
        W.t, P.playing = 0, true else P.playing = not P.playing end
end

function W.Close()
    if not P.S or P.phase == "out" then return end
    P.phase, P.a, P.playing = "out", 0, false
    Snd.Stop(700)
end

-- The window is done with it (Replay.lua's Finish), however it ended.
function W.Ended()
    Snd.Stop(300)
    if P.test then W.TestDone() end
    W.Show(false)
    B.frame:Hide() B.out:Hide() B.edges:Hide()
    if P.moved then
        D.V.stage:ClearAllPoints()
        D.V.stage:SetPoint("TOPLEFT", D.V.root, "TOPLEFT")
        P.moved = false
    end
    D.V.root:SetAlpha(1)
    P.S, P.drag, P.warm = nil, nil, nil
end

-- /warpath film: play it, from the start; again to close it.
function W.Command(arg)
    if P.S then return W.Close() end
    if InCombatLockdown() then Print("your film waits until you're out of combat.") return end
    local clock = debugprofilestop and debugprofilestop() or 0
    local _, class = UnitClass("player")
    local S = W.Make(db, UnitName("player") or "?", class or "WARRIOR")
    if not S or #S.cut == 0 then Print("there isn't enough of your life written down yet for a film. Play on.") return end
    local sound = Snd.Plan(S)
    P.made = debugprofilestop and debugprofilestop() - clock or 0
    if not WorldMapFrame:IsShown() then ToggleWorldMap() end
    local root, L = R.Lend(W)
    if not root then return end
    W.Build(D.V.stage, L + 12)
    BuildBar(D.V.stage, L + 46)
    P.S, P.phase, P.a, P.playing, P.drag, P.warm, B.going = S, "play", 0, true, nil, Warmup(S), nil
    P.test = arg ~= "quiet"
    W.t = 0
    if P.test then W.TestStart() end
    B.vol.Load()
    B.speed:SetText(P.rate .. "x")
    W.Show(true)
    Snd.Start(sound)
    W.Tick(root, 0)
end
