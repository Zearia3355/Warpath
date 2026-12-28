-- Warpath: Replay
-- The replay, inside the game's own map window (docs/design/replay.md,
-- replay-build.md): a frame of Warpath's laid over the map picture, which
-- starts where the real map is looking and ends showing the zone the real
-- map is then set to, so there's no visible jump either way. This file is
-- the window: which campaign, the clock, the bar, the sounds, the map's
-- Replay button and /warpath replay. ReplayDraw.lua draws the map,
-- ReplayHud.lua the words and panels; ReplayPlan.lua decides what happens
-- when.
local ADDON, ns = ...
local C = ns.C
local Plan, D, H, Path = ns.ReplayPlan, ns.ReplayDraw, ns.ReplayHud, ns.Path
local Print = ns.Print

local db, cfg
ns.OnBind(function()
    db, cfg = ns.db, ns.cfg
    if not cfg then return end
    cfg.replay = type(cfg.replay) == "table" and cfg.replay or {}
    local r = cfg.replay
    if r.vol == nil then r.vol = 60 end
    if r.fx == nil then r.fx = true end
    -- 2x is the ordinary speed from 3.10.5 on, for everyone once (Joe,
    -- 2026-12-22, after playing it); what they choose after that stays
    if r.speed == nil or not r.set2x then r.speed, r.set2x = 2, true end
end)

local R = { active = false, u = 0, rate = 2, phase = "off" }
ns.Replay = R

local W, ART = D.W, D.ART
local min, max, exp, log, abs, floor = math.min, math.max, math.exp, math.log, math.abs, math.floor
local Ease, Mix, Clamp = Plan.Ease, Plan.Mix, Plan.Clamp
local INTRO, OUTRO, FADE, HOLD = 1.3, 1.0, 0.3, 6
local SPEEDS = { [0.5] = 1, [1] = 2, [2] = 4, [4] = 0.5 }
local BAR = 44

---------------------------------------------------------------------------
-- What there is to play
---------------------------------------------------------------------------

-- Campaigns newest first, the open one included.
local function Campaigns()
    local list = {}
    if db.campaign then list[1] = db.campaign end
    for _, c in ipairs(db.campaigns or {}) do list[#list + 1] = c end
    table.sort(list, function(a, b) return (a.start or 0) > (b.start or 0) end)
    return list
end

-- The maps a campaign's path touches (cached until the path grows).
local pathMaps = setmetatable({}, { __mode = "k" })
local function PathMaps(c)
    local n = c.path and #c.path or 0
    local open = c == db.campaign and ns.cur.map or nil
    local hit = pathMaps[c]
    if not hit or hit.n ~= n then
        hit = { n = n, maps = {} }
        if Path.Has(c) then
            for _, rec in ipairs(c.path) do
                local s = Path.Unpack(rec, c.start)
                if s then hit.maps[s.map] = true end
            end
        end
        pathMaps[c] = hit
    end
    return hit.maps, open
end

local function HasPath(c, z)
    local maps, open = PathMaps(c)
    if z == nil then return next(maps) ~= nil or open ~= nil end
    return maps[z] or open == z or false
end

local function IsZone(mapID)
    local ok, info = pcall(C_Map.GetMapInfo, mapID)
    return ok and info and info.mapType == 3 and not Plan.Rect(mapID).alone
end

-- What the Replay button on map mapID would play: { src, stay } or nil.
-- check: only say whether there's something, don't plan it.
-- 3.10.1 (players' report, Joe 2026-12-19): on a zone's map it's your
-- latest campaign that went there, as the tooltip says. It used to prefer
-- the latest one with a fight there, so a zone you only rode through
-- tonight played a fight from days before.
local function Pick(mapID, check)
    local zone = mapID and IsZone(mapID) and mapID or nil
    for _, c in ipairs(Campaigns()) do
        if HasPath(c, zone) then
            if check then return true end
            local src = Plan.FromCampaign(c)
            local S = Plan.Build(src, zone)
            if S then return { src = src, S = S, stay = zone, c = c } end
        end
    end
end
R.Pick = Pick

---------------------------------------------------------------------------
-- Sound: the game's own, grim and few
---------------------------------------------------------------------------

local function Play(kit, share, wait)
    if not cfg.sound then return end
    local v = (cfg.replay.vol or 60) / 100 * share
    if v <= 0.001 then return end
    local function Go()
        if C_Sound and C_Sound.PlaySoundWithOptions then
            local ok = pcall(C_Sound.PlaySoundWithOptions, { soundKitID = kit, volumeOverride = v })
            if ok then return end
        end
        if PlaySound then pcall(PlaySound, kit) end
    end
    if wait and wait > 0 then C_Timer.After(wait, Go) else Go() end
end
R.PlayKit = Play

local SFX = {
    kill = function(e)
        Play(46, 1)
        Play(956, 0.5, 0.02)
        if (e.run or 0) >= 3 or (e.mk or 0) >= 2 or e.tag == "grudge" or e.ft == "grudge" or e.tag == "avenged" then
            Play(3090, 0.25 + 0.05 * min(5, e.run or 3), 0.1)
        end
    end,
    death = function(e) Play(956, 0.9) Play(6595, (e and (e.ended or 0) >= 3) and 1.0 or 0.8, 0.15) end,
    fall = function() Play(956, 0.55) end,
    zeppelin = function() Play(362252, 0.4) end,
    lvl = function() Play(888, 0.6) end,
    hearth = function() Play(3226, 0.5, 0.5) end,
    teleport = function() Play(3226, 0.5, 0.5) end,
}

-- What happened between the last tick and this one, while playing forward
-- at ordinary speed; a jump or a drag is silent.
local function Listen(u)
    local S = R.S
    if R.phase ~= "play" or not R.playing or u < R.heard or u - R.heard > 0.6 then
        R.heard = u
        return
    end
    -- the game's own sound for a drop you've won, as your die takes it
    local function Won(o, from)
        if o.win.me and from + o.won > R.heard and from + o.won <= u then Play(31578, 0.5) end
    end
    for _, e in ipairs(S.ev) do
        if e.u > R.heard and e.u <= u and SFX[e.kind] then SFX[e.kind](e) end
    end
    for _, h in ipairs(S.hops) do
        if h.u0 > R.heard and h.u0 <= u and SFX[h.kind] then SFX[h.kind](h) end
    end
    for _, e in ipairs(S.deeds or {}) do
        if e.u > R.heard and e.u <= u and SFX[e.kind] then SFX[e.kind](e) end
        if e.dice then Won(e.dice, e.u) end
        if e.film and e.u <= u and e.u1 > R.heard then ns.BattleFilm.Listen(e.film, R.heard - e.u, u - e.u) end
        if e.trip and e.u <= u and e.u1 > R.heard then
            if e.u > R.heard then Play(3090, 0.25) end -- the way in
            for _, k in ipairs(e.trip.kills) do
                if k.dice then Won(k.dice, e.u + k.a + k.diceAt) end
                local at = e.u + k.a
                if at > R.heard and at <= u then
                    if k.lvl then SFX.lvl() end
                    if k.last then SFX.kill({ run = 3 }) elseif not k.plain then Play(46, k.brief and 0.3 or 0.6) end
                end
            end
            for _, q in ipairs(e.trip.pops) do -- a wipe or a death tolls; a level doesn't
                local at = e.u + q.a
                if (q.wipe or q.skull) and at > R.heard and at <= u then Play(956, q.wipe and 0.7 or 0.45) end
                if q.ding and at > R.heard and at <= u then SFX.lvl() end
            end
        end
    end
    -- Quiet, earned pre-impact tension cue: single low distant rumble gated on
    -- a 9s cooldown and suppressed during rapid back-to-back fights.
    if (R.rate or 1) <= 2 and u - (R.riserHeard or -99) >= 9.0 then
        local creeps = S.creeps or {}
        for i, cr in ipairs(creeps) do
            local at = cr.u1 - 0.88
            if at > R.heard and at <= u then
                local prev = i > 1 and creeps[i - 1].ev or nil
                local gap = prev and (cr.u1 - (prev.u1 or prev.u)) or 99
                if gap >= 5.5 or (cr.highStakes and gap >= 4.2) then
                    R.riserHeard = u
                    Play(3090, 0.12)
                    break
                end
            end
        end
    end
    R.heard = u
end

---------------------------------------------------------------------------
-- The bar: play, previous and next fight, the timeline, speed, follow,
-- volume, close
---------------------------------------------------------------------------

local B = {}
R.bar = B

local function Tip(f, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:AddLine(text, 1, 0.82, 0)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", GameTooltip_Hide)
end

local function Button(parent, w, h, x, tip)
    local b = CreateFrame("Button", nil, parent)
    b:SetSize(w, h)
    b:SetPoint("LEFT", parent, "LEFT", x, 0)
    b:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    Tip(b, tip)
    return b
end

R.Button, R.Tip = Button, Tip -- your film's bar has them too

-- The replays' volume, on a bar at x: the game's slider art, its own little
-- track. slider.Load() shows what's saved.
function R.Volume(bar, x)
    local label = bar:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetPoint("LEFT", bar, "LEFT", x, 0)
    label:SetText("Sound")
    local vol = CreateFrame("Slider", nil, bar)
    vol:SetOrientation("HORIZONTAL")
    vol:EnableMouse(true)
    vol:SetSize(74, 16)
    vol:SetPoint("LEFT", bar, "LEFT", x + 42, 0)
    vol:SetMinMaxValues(0, 100)
    vol:SetValueStep(5)
    if vol.SetObeyStepOnDrag then vol:SetObeyStepOnDrag(true) end
    vol:SetThumbTexture("Interface\\Buttons\\UI-SliderBar-Button-Horizontal")
    local groove = vol:CreateTexture(nil, "BACKGROUND")
    groove:SetColorTexture(0.047, 0.031, 0.02, 1)
    groove:SetPoint("LEFT", vol, "LEFT", 0, 0)
    groove:SetSize(74, 5)
    local fill = vol:CreateTexture(nil, "BORDER")
    fill:SetColorTexture(0.64, 0.16, 0.11, 1)
    fill:SetPoint("LEFT", vol, "LEFT", 0, 0)
    fill:SetHeight(5)
    local loading, test
    vol:SetScript("OnValueChanged", function(_, v)
        v = floor(v / 5 + 0.5) * 5
        fill:SetWidth(max(0.5, 74 * v / 100))
        if loading or cfg.replay.vol == v then return end
        cfg.replay.vol = v
        if test then test:Cancel() end
        test = C_Timer.NewTimer(0.25, function() test = nil Play(46, 1) end)
    end)
    function vol.Load()
        loading = true
        vol:SetValue(cfg.replay.vol or 60)
        fill:SetWidth(max(0.5, 74 * (cfg.replay.vol or 60) / 100))
        loading = false
    end
    Tip(vol, "Sound volume")
    return vol
end

-- u at a point of the timeline, from the cursor
local function CursorU()
    local f = B.line
    local x = GetCursorPosition()
    local s = f:GetEffectiveScale()
    local left, w = f:GetLeft(), f:GetWidth()
    if not (x and s and left and w and w > 14) then return R.u end
    return Clamp((x / s - left - 7) / (w - 14), 0, 1) * R.S.len
end

local function BuildBar(stage, L)
    local bar = CreateFrame("Frame", nil, stage)
    bar:SetFrameLevel(L + 30)
    bar:SetSize(W, BAR)
    bar:EnableMouse(true)
    B.frame = bar
    local bg = bar:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(bar)
    bg:SetColorTexture(0.1, 0.078, 0.05, 0.94)
    local edge = bar:CreateTexture(nil, "BORDER")
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT")
    edge:SetPoint("TOPRIGHT", bar, "TOPRIGHT")
    edge:SetHeight(2)
    edge:SetColorTexture(0.435, 0.341, 0.188, 1)

    -- play and pause
    local play = Button(bar, 30, 30, 8, "Play or pause")
    play.tri = play:CreateTexture(nil, "ARTWORK")
    play.tri:SetTexture(ART .. "play")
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
    play:SetScript("OnClick", function() R.Toggle() end)
    B.play = play

    for i, dir in ipairs({ -1, 1 }) do
        local b = Button(bar, 28, 28, 42 + (i - 1) * 30, dir < 0 and "Previous fight" or "Next fight")
        local side = dir < 0 and "Prev" or "Next"
        b:SetNormalTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. side .. "Page-Up")
        b:SetPushedTexture("Interface\\Buttons\\UI-SpellbookIcon-" .. side .. "Page-Down")
        b:SetScript("OnClick", function() R.Jump(dir) end)
    end

    -- the timeline: marks for kills, deaths and falls, the zones under it
    local line = CreateFrame("Frame", nil, bar)
    line:SetPoint("LEFT", bar, "LEFT", 106, 0)
    line:SetSize(W - 106 - 364, 40)
    line:EnableMouse(true)
    B.line, B.lineW = line, W - 106 - 364
    local track = line:CreateTexture(nil, "BACKGROUND")
    track:SetColorTexture(0.047, 0.031, 0.02, 1)
    track:SetPoint("TOPLEFT", line, "TOPLEFT", 7, -7)
    track:SetSize(B.lineW - 14, 6)
    B.fill = line:CreateTexture(nil, "BORDER")
    B.fill:SetColorTexture(0.64, 0.16, 0.11, 1)
    B.fill:SetPoint("TOPLEFT", line, "TOPLEFT", 7, -7)
    B.fill:SetHeight(6)
    B.knob = line:CreateTexture(nil, "OVERLAY", nil, 1)
    B.knob:SetTexture(C.TEX_STEP)
    B.knob:SetVertexColor(1, 0.82, 0, 1)
    B.knob:SetSize(13, 13)
    B.knobRim = line:CreateTexture(nil, "OVERLAY", nil, 0)
    B.knobRim:SetTexture(C.TEX_STEP)
    B.knobRim:SetVertexColor(0.11, 0.07, 0.02, 1)
    B.knobRim:SetSize(17, 17)
    B.marks = D.Pool(line, "tex", "ARTWORK")
    B.zones = D.Pool(line, "tex", "BACKGROUND", 1)
    B.names = {}
    line:SetScript("OnMouseDown", function()
        R.drag = true
        R.Seek(CursorU())
    end)
    line:SetScript("OnMouseUp", function() R.drag = false end)
    Tip(line, "Drag to any moment")

    local right = W - 364 + 6
    B.clock = bar:CreateFontString(nil, "OVERLAY")
    B.clock:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    B.clock:SetPoint("LEFT", bar, "LEFT", right, 0)
    B.clock:SetTextColor(1, 1, 1, 1)

    local speed = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    speed:SetSize(46, 24)
    speed:SetPoint("LEFT", bar, "LEFT", right + 54, 0)
    speed:SetScript("OnClick", function()
        R.rate = SPEEDS[R.rate] or 1
        cfg.replay.speed = R.rate
        R.ShowSpeed()
    end)
    Tip(speed, "Speed")
    B.speed = speed

    local follow = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    follow:SetSize(24, 24)
    follow:SetPoint("LEFT", bar, "LEFT", right + 108, 0)
    local label = follow.Text or follow:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetFontObject("GameFontNormalSmall")
    label:ClearAllPoints()
    label:SetPoint("LEFT", follow, "RIGHT", 0, 1)
    label:SetText("Follow me")
    follow:SetScript("OnClick", function(self) R.SetFollow(self:GetChecked()) end)
    Tip(follow, "Follow you across zones, or stay in one")
    B.follow = follow

    B.vol = R.Volume(bar, right + 196)

    local close = CreateFrame("Button", nil, bar, "UIPanelCloseButton")
    close:SetSize(28, 28)
    close:SetPoint("RIGHT", bar, "RIGHT", -6, 0)
    close:SetScript("OnClick", function() R.Close() end)
    B.close = close
end

function R.ShowSpeed()
    B.speed:SetText((R.rate == 0.5 and "0.5" or tostring(R.rate)) .. "x")
end

local function UX(u) return 7 + (B.lineW - 14) * Clamp(u / R.S.len, 0, 1) end

-- marks and zones, for a new plan (combat ticks start neutral bronze until passed
-- so the timeline never spoils whether an upcoming encounter is a kill, death, or gag)
local function PaintTick(tk, revealed)
    local t, e = tk.t, tk.e
    if not revealed then
        t:SetColorTexture(0.72, 0.58, 0.34, 1)
        t:SetSize(3, 16)
    else
        local big = e.kind ~= "fall"
        if e.kind == "kill" then t:SetColorTexture(1, 0.82, 0, 1)
        elseif e.kind == "death" then t:SetColorTexture(1, 1, 1, 1)
        else t:SetColorTexture(0.55, 0.53, 0.47, 1) end
        t:SetSize(3, big and 18 or 11)
    end
    tk.revealed = revealed
end

local function Marks()
    local S = R.S
    B.marks.n = 0
    B.evTicks = {}
    for _, e in ipairs(S.ev) do
        local t = D.Take(B.marks)
        t:ClearAllPoints()
        t:SetPoint("CENTER", B.line, "TOPLEFT", UX(e.u), -10)
        local tk = { t = t, e = e }
        PaintTick(tk, e.u <= (R.u or 0))
        B.evTicks[#B.evTicks + 1] = tk
    end
    -- deeds that stop the clock: a run or match spans its card, the rest a tick
    for _, e in ipairs(S.deeds or {}) do
        if not e.quiet then
            local t = D.Take(B.marks)
            t:SetColorTexture(0.85, 0.62, 0.2, 1)
            t:ClearAllPoints()
            local inside = e.kind == "run" or e.kind == "bg"
            local a = UX(e.u)
            local w = inside and max(3, UX(e.u1 or e.u) - a) or 3
            t:SetPoint("LEFT", B.line, "TOPLEFT", a - 1, -10)
            t:SetSize(w, inside and 8 or 12)
        end
    end
    D.Done(B.marks)
    B.zones.n = 0
    for _, fs in ipairs(B.names) do fs:Hide() end
    for i, m in ipairs(S.maps) do
        local a = UX(m.u)
        local b = S.maps[i + 1] and UX(S.maps[i + 1].u) or B.lineW - 7
        local t = D.Take(B.zones)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", B.line, "TOPLEFT", a, -23)
        t:SetSize(max(1, b - a - 1), 14)
        m.bar = t
        local fs = B.names[i]
        if not fs then
            fs = B.line:CreateFontString(nil, "ARTWORK")
            fs:SetFont("Fonts\\FRIZQT__.TTF", 10, "")
            B.names[i] = fs
        end
        local name = ns.MapName(m.z)
        local short = name:gsub("^The ", "")
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", B.line, "TOPLEFT", a + 4, -30)
        fs:SetText(name)
        if (fs:GetStringWidth() or 0) > b - a - 7 then fs:SetText(short) end
        if (fs:GetStringWidth() or 0) > b - a - 7 then fs:SetText("") end
        fs:Show()
        m.label = fs
    end
    D.Done(B.zones)
    B.lastMap = nil
end

local function UpdateBar(u, t)
    local x = UX(u)
    B.fill:SetWidth(max(0.5, x - 7))
    B.knob:ClearAllPoints()
    B.knob:SetPoint("CENTER", B.line, "TOPLEFT", x, -10)
    B.knobRim:ClearAllPoints()
    B.knobRim:SetPoint("CENTER", B.line, "TOPLEFT", x, -10)
    local playing = R.playing and u < R.S.len
    B.play.tri:SetShown(not playing)
    for _, t2 in ipairs(B.play.bars) do t2:SetShown(playing) end
    B.clock:SetText(date("%H:%M", t))
    for _, tk in ipairs(B.evTicks or {}) do
        local rev = tk.e.u <= u
        if tk.revealed ~= rev then PaintTick(tk, rev) end
    end
    local m = Plan.MapAt(R.S, u)
    if B.lastMap ~= m then
        for i, z in ipairs(R.S.maps) do
            local me = z == m
            if z.bar then
                if me then z.bar:SetColorTexture(0.48, 0.35, 0.13, 1)
                else z.bar:SetColorTexture(i % 2 == 0 and 0.2 or 0.149, i % 2 == 0 and 0.161 or 0.118, i % 2 == 0 and 0.106 or 0.078, 1) end
            end
            if z.label then
                if me then z.label:SetTextColor(1, 1, 1, 1) else z.label:SetTextColor(0.78, 0.71, 0.56, 1) end
            end
        end
        B.lastMap = m
    end
end

---------------------------------------------------------------------------
-- The window
---------------------------------------------------------------------------

local root

local function Host() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) end

-- Where the real map is looking, on the replay's plane: middle and width.
-- nil when the open map isn't on it (the world map).
local function RealView()
    local sc = WorldMapFrame.ScrollContainer
    local id = WorldMapFrame:GetMapID()
    if not (sc and id) then return end
    local r = Plan.Rect(id)
    if r.alone then return end
    local ok, nx, ny, scale = pcall(function()
        return sc:GetNormalizedHorizontalScroll(), sc:GetNormalizedVerticalScroll(), sc:GetCanvasScale()
    end)
    if not ok or not nx or not ny or not scale or scale <= 0 then return end
    local cw, childW = sc:GetWidth(), sc.Child and sc.Child:GetWidth()
    if not (cw and childW and childW > 0) then return end
    return { x = r.x + nx * r.w, y = r.y + ny * r.h, w = cw / (childW * scale) * r.w, f = 0 }
end

-- The view the real map gives zone z when it's set to it: all of it.
local function ZoneView(z)
    local r = Plan.Rect(z)
    local cw, ch = Host():GetSize()
    local fit = (cw and ch and ch > 0) and max(1, (cw / ch) / (W / 668)) or 1
    return { x = r.x + r.w / 2, y = r.y + r.h / 2, w = r.w * fit, f = 0 }
end

local function Blend(a, b, f)
    if not a then return b end
    return { x = Mix(a.x, b.x, f), y = Mix(a.y, b.y, f), w = exp(Mix(log(a.w), log(b.w), f)), f = Mix(a.f or 0, b.f or 0, f) }
end

local function Shot(u)
    local x, y, w, f = Plan.Shot(R.S, u)
    return { x = x, y = y, w = w, f = f }
end

-- How long the camera takes from view a to b: longer the further it goes
-- (in widths and in zoom), so a long way is never a lurch.
local function Travel(a, b, least)
    if not a then return least end
    local far = abs(log(a.w / b.w)) + math.sqrt((a.x - b.x) ^ 2 + (a.y - b.y) ^ 2) / min(a.w, b.w)
    return Clamp(0.6 + 0.45 * far, least, 3)
end

---------------------------------------------------------------------------
-- From the page into the world (3.10, Joe 2026-12-18, concept A): Replay on
-- a campaign's page lifts the page's printed map plate off the book; it
-- grows into the map window over the book, and the live replay comes up over
-- it, its sepia draining. When the replay finishes, the same cut runs back
-- onto the page. A click skips to the end. The plate is the page's own map
-- frame, lent to the screen for the move.
-- 3.10.6 (Joe, 2026-12-22: "weird book pop-off / pop-up behavior"): nothing
-- printed is ever faded. The client draws a MOD texture whatever its alpha,
-- so the sinking book and the dissolving plate left their prints dark over
-- the map until they were hidden. The book lies still until the plate
-- covers it, and the replay fades over the plate, not the plate over it.
---------------------------------------------------------------------------

local LIFT = { len = 0.6, up = 0.08, grow0 = 0.04, grow1 = 0.42, map0 = 0.36, map1 = 0.56, drain0 = 0.4, rise = 6 }
R.LIFT = LIFT
local SEPIA = { 0.85, 0.7, 0.5 }
R.SEPIA = SEPIA

-- How it looks a seconds in (0 .. LIFT.len), from the plate's rect to the
-- map window's (screen units, left/bottom/right/top): the window the plate
-- shows through, how much of the replay shows over it, and the replay's
-- sepia. The way back plays the same with a running down.
function R.LiftAt(a, from, to)
    local g = Ease((a - LIFT.grow0) / (LIFT.grow1 - LIFT.grow0))
    local up = Ease(a / LIFT.up) * (1 - g) * LIFT.rise
    local rect = {}
    for i = 1, 4 do rect[i] = Mix(from[i], to[i], g) end
    rect[2], rect[4] = rect[2] + up, rect[4] + up
    local drain = Ease((a - LIFT.drain0) / (LIFT.len - LIFT.drain0))
    local map = Ease((a - LIFT.map0) / (LIFT.map1 - LIFT.map0))
    return {
        rect = rect, grow = g,
        map = map,                               -- the replay comes up over the print
        sepia = map * (1 - drain),               -- in sepia (MOD: its strength is its colour), draining to colour
    }
end

local holder
local function ScreenRect(f)
    local l, b, w, h = f:GetRect()
    if not (l and w) then return end
    local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return { l * k, b * k, (l + w) * k, (b + h) * k }
end

-- the page's frame, shown through a window: scaled so its plate covers the
-- window, the plate's middle on the window's
local function Lay(L, o)
    local r = o.rect
    holder:ClearAllPoints()
    holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", r[1], r[2])
    holder:SetSize(max(1, r[3] - r[1]), max(1, r[4] - r[2]))
    local p = L.plate -- in the page's units, y down from its top
    local pw, ph = p[3] - p[1], p[4] - p[2]
    local k0 = L.k0
    local k = exp(Mix(log(k0), log(max((r[3] - r[1]) / pw, (r[4] - r[2]) / ph)), o.grow))
    local f = L.frame
    f:SetScale(k)
    f:ClearAllPoints()
    local cx, cy = (r[1] + r[3]) / 2, (r[2] + r[4]) / 2
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cx / k - (p[1] + p[3]) / 2, cy / k + (p[2] + p[4]) / 2)
end

local function Book() return _G.WarpathChronicle end

local function LiftApply(L)
    local o = R.LiftAt(Clamp(L.a, 0, LIFT.len), L.from, L.to)
    Lay(L, o)
    -- the way in: the book goes once the plate lies over all of it
    if L.dir > 0 and L.covers and o.grow >= 1 then ns.Chronicle.Shut() end
    if R.sepia then
        local s = o.sepia
        R.sepia:SetVertexColor(Mix(1, SEPIA[1], s), Mix(1, SEPIA[2], s), Mix(1, SEPIA[3], s), 1)
        R.sepia:SetShown(s > 0.004)
    end
    if root then root:SetAlpha(o.map) end
    return o
end

-- The replay's picture off the map window, where it stood (so the window can
-- close under it on the way back), and onto it again.
local function Free(on)
    if not root or (R.free or false) == on then return end
    local host = Host()
    if on then
        local r = ScreenRect(root)
        if not r then return end
        local k = root:GetEffectiveScale() / UIParent:GetEffectiveScale()
        R.free = true
        root:SetParent(UIParent)
        root:SetScale(k)
        root:ClearAllPoints()
        root:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", r[1] / k, r[2] / k)
        root:SetSize((r[3] - r[1]) / k, (r[4] - r[2]) / k)
    else
        R.free = nil
        root:SetParent(host)
        root:SetScale(1)
        root:ClearAllPoints()
        root:SetAllPoints(host)
        root:SetFrameStrata("HIGH")
        root:SetFrameLevel(R.level)
    end
end

-- The replay over the plate for the move (both over the book, which lies
-- over the map window), and back in its place after.
local function Above(on)
    if not root then return end
    root:SetFrameStrata(on and "FULLSCREEN_DIALOG" or "HIGH")
    root:SetFrameLevel(R.level)
    R.curtain:SetShown(on and not R.free)
end

-- The page lays its map out against the page itself (Book.Box with P.L),
-- and the map frame covers the page exactly, so the same offsets hold on
-- the map frame: pin them there for the move, and back after. (The page
-- and the map frame's parent both cover the page: same offsets.)
local function Rehome(f, froms, to)
    local moved = {}
    local kids = { f:GetRegions() }
    for _, c in ipairs({ f:GetChildren() }) do kids[#kids + 1] = c end
    for _, r in ipairs(kids) do
        local pts, hit = {}, false
        for i = 1, (r.GetNumPoints and r:GetNumPoints() or 0) do
            local pt, rel, rp, x, y = r:GetPoint(i)
            if rel and froms[rel] then
                hit = true
                pts[i] = { pt, to, rp, x, y, rel }
            else
                pts[i] = { pt, rel, rp, x, y }
            end
        end
        if hit then
            r:ClearAllPoints()
            for _, q in ipairs(pts) do r:SetPoint(q[1], q[2], q[3], q[4], q[5]) end
            moved[#moved + 1] = { r, pts }
        end
    end
    return moved
end

-- Give the page's frame back, and the book its look.
local function LiftEnd(L, keepBook)
    if not L or L.done then return end
    L.done = true
    local f = L.frame
    for _, m in ipairs(L.moved or {}) do
        local r = m[1]
        r:ClearAllPoints()
        for _, q in ipairs(m[2]) do r:SetPoint(q[1], q[6] or q[2], q[3], q[4], q[5]) end
    end
    f:SetParent(L.home)
    f:SetScale(1)
    f:ClearAllPoints()
    f:SetAllPoints(L.home)
    if holder then holder:Hide() end
    if R.sepia then R.sepia:Hide() end
    if not keepBook then ns.Chronicle.Shut() end
    if R.lift == L then R.lift = nil end
    Above(false)
    if root then root:SetAlpha(1) end
end
-- A click skips the move, either way.
R.LiftEnd = function()
    local L = R.lift
    if not L then return end
    LiftEnd(L, L.dir < 0)
    if L.dir < 0 then R.Back() end
end

-- src: the page's { frame, home, rect } (ChronCampaigns.LiftFrom). to: the
-- map window. dir 1 into the world, -1 back onto the page.
local function LiftBegin(src, to, dir)
    if not (src and src.frame and src.rect and to) then return end
    local f = src.frame
    local home = ScreenRect(f)
    if not home then return end
    if not holder then
        holder = CreateFrame("Frame", "WarpathReplayLift", UIParent)
        holder:SetFrameStrata("FULLSCREEN_DIALOG")
        if holder.SetClipsChildren then holder:SetClipsChildren(true) end
        holder:EnableMouse(true) -- a click skips, as on the replay
        holder:SetScript("OnMouseDown", function() R.LiftEnd() end)
    end
    local p = src.rect
    local k = f:GetEffectiveScale() / UIParent:GetEffectiveScale()
    -- the plate's rect on the screen (page units are y down from the page's top)
    local from = { home[1] + p[1] * k, home[4] - p[4] * k, home[1] + p[3] * k, home[4] - p[2] * k }
    local b = Book()
    local L = { frame = f, home = src.home or f:GetParent(), plate = p, k0 = k, from = from, to = to,
        dir = dir, a = dir > 0 and 0 or LIFT.len }
    -- a large map window hides the whole book behind the plate; beside a
    -- small one the book would be left standing, so it goes as the plate lifts
    local at = b and ScreenRect(b)
    L.covers = at and to[1] <= at[1] and to[2] <= at[2] and to[3] >= at[3] and to[4] >= at[4]
    L.moved = Rehome(f, { [L.home] = true, [src.page or L.home] = true }, f)
    f:SetParent(holder)
    holder:Show()
    R.lift = L
    Above(true)
    if dir > 0 and not L.covers then ns.Chronicle.Shut() end
    LiftApply(L)
    return L
end

local function LiftTick(dt)
    local L = R.lift
    if not L then return end
    -- the book closed on the way back (Escape): nothing to land on
    if L.dir < 0 and not ns.Chronicle.Shown() then return R.LiftEnd() end
    L.a = L.a + dt * L.dir
    LiftApply(L)
    if (L.dir > 0 and L.a >= LIFT.len) or (L.dir < 0 and L.a <= 0) then
        R.LiftEnd()
    end
end

local function Finish()
    if R.film then
        local film = R.film
        R.film = nil
        film.Ended()
        B.frame:Show()
    end
    if R.lift then LiftEnd(R.lift, R.lift.dir < 0) end
    Free(false)
    R.active, R.phase, R.playing = false, "off", false
    ns.replay.active = false
    if root then
        root:SetScript("OnUpdate", nil)
        root:Hide()
    end
    D.Clear()
    H.Clear()
    if ns.Redraw then ns.Redraw() end
end

-- At once: a fight began, the map was changed.
function R.Stop()
    R.page = nil
    if R.active then Finish() end
end

-- The map window closed under it (its X, the map key, Escape). A replay from
-- a campaign's page goes back to that page however you leave it (3.10.6;
-- only its own Close did). A frame later: Escape shuts every window it finds
-- in one go, the book too if it were back already.
function R.MapHidden()
    if R.free or not R.active then return end
    local pg = R.page
    R.Stop()
    if not pg then return end
    C_Timer.After(0, function()
        if R.active or WorldMapFrame:IsShown() or InCombatLockdown() then return end
        ns.Chronicle.Back(pg.c, pg.guest)
    end)
end

-- Ease to the whole zone, show the real map there, fade.
function R.Close()
    if not R.active then return end
    if R.film then return R.film.Close() end
    if R.phase == "outro" or R.phase == "back" then return end
    if R.page and not InCombatLockdown() and R.Return() then return end
    local z = R.S.stay or Plan.MapAt(R.S, R.u).z
    R.outFrom = R.cam or Shot(R.u)
    R.outTo = ZoneView(z)
    R.outZone = z
    R.outT = Travel(R.outFrom, R.outTo, OUTRO)
    R.phase, R.a, R.playing = "outro", 0, false
end

function R.Toggle()
    if not R.active or R.phase == "outro" then return end
    if R.film then return R.film.Toggle(true) end
    R.idle = 0
    if R.u >= R.S.len then
        R.Seek(0)
        R.playing = true
    else
        R.playing = not R.playing
    end
    R.heard, R.riserHeard = R.u, -99
end

function R.Seek(u)
    if not R.active then return end
    R.u = Clamp(u, 0, R.S.len)
    R.heard, R.riserHeard, R.idle = R.u, -99, 0
    if R.phase == "intro" then R.phase = "play" end
end

-- to the moment before the next (or previous) fight
function R.Jump(dir)
    if not R.active then return end
    local u, to = R.u, nil
    for _, e in ipairs(R.S.ev) do
        local a = max(0, e.u - 2.4)
        if dir > 0 and a > u + 0.15 then to = a break end
        if dir < 0 and a < u - 0.8 then to = a end
    end
    R.Seek(to or (dir > 0 and R.S.len or 0))
end

-- Load plan S at real time t (or the start).
local function Use(S, t)
    R.S = S
    D.Load(S)
    ns.ReplayRead.Load(S)
    ns.ReplayVoice.Load(S)
    H.Reset()
    R.u = t and Plan.When(S, t) or 0
    R.heard, R.riserHeard = R.u, -99
    Marks()
    B.follow:SetChecked(not S.stay)
end

-- Follow you across zones, or stay in the zone you're in: the same moment.
function R.SetFollow(on)
    if not R.active then return end
    local t = Plan.Time(R.S, R.u)
    local stay = nil
    if not on then stay = R.home or Plan.MapAt(R.S, R.u).z end
    local S = Plan.Build(R.src, stay)
    if not S then
        B.follow:SetChecked(not R.S.stay)
        return
    end
    Use(S, t)
end

local function Tick(_, dt)
    dt = min(dt or 0, 0.1)
    if not D.Layout() then return end
    local S = R.S
    R.a = R.a + dt
    local cam
    if R.phase == "back" then
        -- onto the page: the replay holds still under the plate (LiftTick)
        cam = R.cam or Shot(R.u)
        R.cam = cam
        local o = D.Frame(R.u, cam)
        H.Frame(S, R.u, o, cam.f or 0, 1)
        UpdateBar(R.u, o.me.t)
        return LiftTick(dt)
    end
    if R.lift then LiftTick(dt) end
    if R.phase == "intro" then
        if not R.lift then root:SetAlpha(Ease(R.a / FADE)) end
        local into = R.into or INTRO
        cam = Blend(R.from, Shot(0), Ease(R.a / into))
        -- the map you were looking at stays under the camera as it leaves
        if R.fromMap then cam.extra = { z = R.fromMap, a = 1 - Ease(R.a / into) } end
        if R.a >= into then R.phase = "play" end
    elseif R.phase == "play" then
        root:SetAlpha(1)
        if R.playing and not R.drag then
            local eff = Plan.EffectiveRate and Plan.EffectiveRate(S, R.u, R.rate) or R.rate
            R.u = min(S.len, R.u + dt * eff)
        end
        if R.drag then R.u = Clamp(CursorU(), 0, S.len) R.heard = R.u end
        if R.u >= S.len and not R.drag then
            R.playing = false
            R.idle = H.SaveHeld() and 0 or (R.idle or 0) + dt   -- not while the mouse is on its button
            if R.idle >= HOLD then R.Close() end
        end
        cam = Shot(R.u)
    else
        local out = R.outT or OUTRO
        local f = Ease(R.a / out)
        cam = Blend(R.outFrom, R.outTo, f)
        cam.extra = { z = R.outZone, a = f }
        if R.a >= out and not R.mapSet then
            R.mapSet = true
            if not InCombatLockdown() and WorldMapFrame:GetMapID() ~= R.outZone then
                R.ourChange = true
                pcall(WorldMapFrame.SetMapID, WorldMapFrame, R.outZone)
                R.ourChange = false
            end
        end
        root:SetAlpha(1 - Ease((R.a - out) / FADE))
        if R.a >= out + FADE then return Finish() end
    end
    R.cam = cam
    Listen(R.u)
    local o = D.Frame(R.u, cam)
    H.Frame(S, R.u, o, cam.f or 0, R.phase == "outro" and 1 - Ease(R.a / ((R.outT or OUTRO) * 0.7)) or 1)
    -- the bar slides up as it starts, and down as it ends
    local slide = R.phase == "intro" and 1 - Ease(R.a / 0.5) or R.phase == "outro" and Ease(R.a / 0.6) or 0
    B.frame:ClearAllPoints()
    B.frame:SetPoint("TOPLEFT", D.V.stage, "TOPLEFT", 0, -(D.V.SH - BAR + slide * BAR))
    UpdateBar(R.u, o.me.t)
end

local hooked
local function Hook()
    if hooked then return end
    hooked = true
    WorldMapFrame:HookScript("OnHide", R.MapHidden)
    hooksecurefunc(WorldMapFrame, "OnMapChanged", function()
        if R.active and not R.ourChange then R.Stop() end
    end)
    local ev = CreateFrame("Frame")
    ev:RegisterEvent("PLAYER_REGEN_DISABLED")
    ev:SetScript("OnEvent", R.Stop)
end

-- Over whatever other addons lay on the map window, which stays as it is under
-- the replay: the Dungeon Journal's dungeon map goes up to 9600, its marks some
-- 65 more (Joe, 2026-12-28). 10000 is the client's top; a replay needs about 80.
R.LEVEL = 9800

-- Something big lies on the map window. Then a page's plate can't grow into it:
-- that move lifts the replay above every window, and the journal's map follows.
local function Covered()
    local host = Host()
    local r = ScreenRect(host)
    if not r then return false end
    for _, p in ipairs({ WorldMapFrame, host }) do
        for _, f in ipairs({ p:GetChildren() }) do
            if f ~= root and f ~= R.curtain and f:IsVisible() and f:GetFrameLevel() > 5000 then
                local q = ScreenRect(f)
                if q and (min(q[3], r[3]) - max(q[1], r[1])) * (min(q[4], r[4]) - max(q[2], r[2])) > 0.5 * (r[3] - r[1]) * (r[4] - r[2]) then return true end
            end
        end
    end
    return false
end

local function Setup()
    if root then return true end
    local host = Host()
    if not host then return false end
    local L = R.LEVEL
    R.level = L
    -- under the plate as it grows: not the live map, which would only flash by
    local cur = CreateFrame("Frame", nil, host)
    cur:SetAllPoints(host)
    cur:SetFrameStrata("HIGH")
    cur:SetFrameLevel(L - 1)
    cur.bg = cur:CreateTexture(nil, "BACKGROUND")
    cur.bg:SetAllPoints(cur)
    cur.bg:SetColorTexture(0.05, 0.04, 0.035, 1)
    cur:Hide()
    R.curtain = cur
    root = CreateFrame("Frame", "WarpathReplay", host)
    root:SetAllPoints(host)
    root:SetFrameStrata("HIGH")
    root:SetFrameLevel(L)
    if root.SetClipsChildren then root:SetClipsChildren(true) end
    root:EnableMouse(true)
    if root.EnableMouseWheel then root:EnableMouseWheel(true) end
    root:SetScript("OnMouseWheel", function() end)
    root:SetScript("OnMouseDown", function()
        if R.lift then return R.LiftEnd() end
        R.Toggle()
    end)
    local bg = root:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(root)
    bg:SetColorTexture(0.5, 0.545, 0.51, 1)
    root:Hide()
    R.root = root
    D.Build(root, L)
    -- the map, then a dungeon's own map or a battleground's film over it, then the words and the bar
    ns.ReplayInside.Build(D.V.stage, L + 18)
    H.Build(D.V.stage, L + 12)
    H.V.layers[#H.V.layers + 1] = ns.ReplayInside.V.root
    H.V.match = ns.BattleFilm.Build(D.V.stage, L + 18)
    H.V.layers[#H.V.layers + 1] = H.V.match.root
    ns.ReplayDice.Build(D.V.stage, L + 38) -- over the words, under the bar
    H.V.layers[#H.V.layers + 1] = ns.ReplayDice.V.root
    BuildBar(D.V.stage, L + 14)
    -- the plate's sepia over the whole window, draining as it lands (concept A)
    local veil = CreateFrame("Frame", nil, root)
    veil:SetAllPoints(root)
    veil:SetFrameLevel(L + 60)
    R.sepia = veil:CreateTexture(nil, "OVERLAY")
    R.sepia:SetAllPoints(veil)
    R.sepia:SetColorTexture(1, 1, 1, 1)
    R.sepia:SetBlendMode("MOD")
    R.sepia:Hide()
    Hook()
    return true
end

-- Your film plays in this window too (Film.lua): it draws itself and keeps its
-- own time; the window's rules stay (a fight, a map change or Escape ends it).
function R.Lend(film)
    if not Setup() then return end
    if R.active then Finish() end
    R.film, R.page = film, nil
    R.active, R.phase, R.playing = true, "film", false
    ns.replay.active = true
    B.frame:Hide()
    root:SetAlpha(0)
    root:Show()
    root:SetScript("OnUpdate", film.Tick)
    if R.button then R.button:Hide() end
    return root, R.level
end
R.Finish = Finish

-- Play pick { src, S, stay } in the map window.
function R.Play(pick, lift, page)
    if not Setup() then return end
    if R.active then Finish() end
    R.src, R.home = pick.src, pick.stay
    R.camp = ns.Campaign.Mine(pick.c) and pick.c or nil -- yours: the end card can save it to your favorites
    R.active, R.phase, R.a, R.drag, R.idle, R.mapSet = true, "intro", 0, false, 0, false
    ns.replay.active = true
    R.rate = cfg.replay.speed or 2
    R.playing = true
    R.from = not lift and RealView() or nil -- out of the page: the plate brings you to the start
    R.fromMap = R.from and WorldMapFrame:GetMapID() or nil
    D.Layout()
    Use(pick.S)
    R.into = Travel(R.from, Shot(0), INTRO)
    R.ShowSpeed()
    B.vol.Load()
    root:SetAlpha(0)
    root:Show()
    root:SetScript("OnUpdate", Tick)
    if R.button then R.button:Hide() end
    R.page = page
    if lift and (Covered() or not LiftBegin(lift, ScreenRect(root), 1)) then ns.Chronicle.Shut() end
    Tick(root, 0)
end

---------------------------------------------------------------------------
-- Starting one
---------------------------------------------------------------------------

-- /warpath replay [hours]
function R.Command(arg)
    if R.active then return R.Close() end
    local hours = tonumber(arg)
    if not WorldMapFrame:IsShown() then
        if InCombatLockdown() then Print("open your map first; I can't do that for you in combat.") return end
        ToggleWorldMap()
    end
    local pick
    if hours then
        hours = min(24, max(1, hours))
        local src = Plan.FromRecent(hours)
        local S = Plan.Build(src)
        if S then pick = { src = src, S = S } end
        if not pick then Print(("nothing to replay in the last %d hours."):format(hours)) return end
    else
        pick = Pick(nil)
        if not pick then Print("nothing to replay yet: your campaigns keep their way from now on.") return end
    end
    R.Play(pick)
end

-- One campaign's own replay, for its page in the chronicle (Joe,
-- 2026-12-16: the button always there, greyed out when there's nothing):
-- { src, S, c } or nil and why, in a line for the button's tooltip. Planned
-- once per campaign until its path grows.
local planned = setmetatable({}, { __mode = "k" })
function R.ForCampaign(c)
    if not c then return nil, "No road to replay yet." end
    local n = c.path and #c.path or 0
    local hit = planned[c]
    if hit and hit.n == n and c ~= db.campaign then return hit.pick, hit.why end
    local pick, why
    if not Path.Has(c) and not (c == db.campaign and HasPath(c)) then
        -- campaigns from before paths were kept (db.pathFrom: the first
        -- login with Path.lua) never got one
        local from = db.pathFrom
        if c ~= db.campaign and (not from or (c.stop or c.start or 0) < from) then
            why = "No replay: this campaign was recorded before replays existed."
        else
            why = "No road to replay yet."
        end
    else
        local src = Plan.FromCampaign(c)
        local S = Plan.Build(src)
        if S then pick = { src = src, S = S, c = c } else why = "No road to replay yet." end
    end
    planned[c] = { n = n, pick = pick, why = why }
    return pick, why
end

-- The chronicle's Replay button: the book closes, the map opens, it plays.
-- who: a friend's first name, for a campaign they sent (3.9.0), on the end
-- card. True when it plays.
-- 3.10 (concept A): the page that asked lends its map plate (R.liftFrom,
-- set by the Replay button), which grows over the book into the map window.
-- Without a plate to lend (or with the effects off) the book just closes. It
-- comes back to this page either way (R.page).
function R.PlayCampaign(c, who)
    local lift = R.liftFrom
    R.liftFrom = nil
    local pick, why = R.ForCampaign(c)
    if not pick then Print(why:lower():gsub("^no replay: ", ""):gsub("%.$", "") .. ".") return end
    if who then pick.src.title = ("%s's campaign of %s"):format(who, pick.src.day) end
    if lift and (InCombatLockdown() or not (cfg.replay and cfg.replay.fx ~= false)) then lift = nil end
    local page = ns.Chronicle.Shown() == "campaigns" and { c = c, guest = ns.Chron.view.guest } or nil
    local hide = not lift and ns.Chronicle.Shut
    if not WorldMapFrame:IsShown() then
        if InCombatLockdown() then Print("open your map first; I can't do that for you in combat.") return end
        if hide then hide() end
        ToggleWorldMap()
    elseif hide then
        hide()
    end
    if R.active then Finish() end
    R.Play(pick, lift, page)
    return true
end

-- The way back (concept A): the map window closes first, under the replay's
-- picture (it used to stand open behind the book and vanish at the end, black
-- surround and all); the book lies open where it was, on the same campaign as
-- you left it, and the picture shrinks back into its plate.
function R.Return()
    local pg = R.page
    if not pg then return false end
    Free(true)
    if WorldMapFrame:IsShown() then HideUIPanel(WorldMapFrame) end
    ns.Chronicle.Back(pg.c, pg.guest)
    local fx = cfg.replay and cfg.replay.fx ~= false
    local src = fx and R.free and ns.ChronCampaigns.LiftFrom()
    if not (src and LiftBegin(src, ScreenRect(root), -1)) then
        R.Back()
        return true
    end
    R.phase, R.a, R.playing = "back", 0, false
    return true
end

-- Back on the page: the replay is over.
function R.Back()
    R.page = nil
    Finish()
end

-- The Replay button, beside the crossed swords on the map.
local function ButtonTip(self)
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    GameTooltip:AddLine("Replay", 1, 0.82, 0)
    local id = WorldMapFrame:GetMapID()
    if not self.can then
        GameTooltip:AddLine("Nothing to replay on this map yet.", 0.8, 0.8, 0.8)
    else
        GameTooltip:AddLine(id and IsZone(id) and "Your latest campaign in this zone"
            or "Your latest campaign, following you across zones", 1, 1, 1)
    end
    GameTooltip:AddLine("Right-click the crossed swords to hide this button.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
end

function R.SetupButton()
    if R.button or not WorldMapFrame then return end
    local host = Host()
    local b = CreateFrame("Button", "WarpathReplayButton", host)
    b:SetSize(31, 31)
    b:SetFrameStrata("HIGH")
    b:SetFrameLevel(host:GetFrameLevel() + 3000)
    ns.MapButtonArt(b, 1)
    b.icon:SetTexture(ART .. "play")
    b.icon:SetTexCoord(0, 1, 0, 1)
    b.icon:SetSize(17, 17)
    b.icon:ClearAllPoints()
    b.icon:SetPoint("CENTER", 1, 1)
    b:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    local swords = _G.WarpathMapButton
    if swords then b:SetPoint("TOPRIGHT", swords, "TOPLEFT", -2, 0) else b:SetPoint("TOPRIGHT", host, "TOPRIGHT", -40, -6) end
    b:SetScript("OnClick", function()
        GameTooltip:Hide()
        local pick = Pick(WorldMapFrame:GetMapID())
        if pick then R.Play(pick) else Print("nothing to replay on this map.") end
    end)
    b:SetScript("OnEnter", ButtonTip)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    R.button = b
end

-- 3.9.0 (Joe, 2026-12-16: "perma on by default"): always on the map, a
-- layer (cfg.layers.replay) turns it off; greyed where there's nothing to
-- play. Claude's call: it stays when Warpath's marks are hidden (the swords),
-- since a replay doesn't draw them; hidden while one plays.
function R.RefreshButton()
    local b = R.button
    if not b then return end
    local id = WorldMapFrame:GetMapID()
    local show = cfg.layers and cfg.layers.replay ~= false and not R.active and id and not ns.Secret(id)
    b:SetShown(show and true or false)
    if not show then return end
    b.can = Pick(id, true) and true or false
    if b.icon.SetDesaturated then b.icon:SetDesaturated(not b.can) end
    b.icon:SetVertexColor(b.can and 1 or 0.6, b.can and 1 or 0.6, b.can and 1 or 0.6)
end
