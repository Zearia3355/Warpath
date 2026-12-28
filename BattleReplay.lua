-- Warpath: BattleReplay
-- The Battlegrounds tab's Replay: one whole match as a film (BattleFilm.lua
-- reads what was recorded and draws it), over the game's map window like the
-- campaign replay (Replay.lua). This file is the window: which match, the
-- clock and the bar.
--
-- The clock runs in the film's own seconds, slow on the moments and quick over
-- the quiet; BR.u is the match's time then.
local ADDON, ns = ...
local C, Film, Plan = ns.C, ns.BattleFilm, ns.ReplayPlan

local BR = { active = false, v = 0, u = 0 }
ns.BattleReplay = BR

local W, BAR = ns.ReplayDraw.W, Film.BAR
local min, max = math.min, math.max
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\replay\\"
local SPEEDS = { [1] = 2, [2] = 4, [4] = 0.5, [0.5] = 1 }
local LX, LW = 52, W - 52 - 430 -- the timeline: from, and how long
local UNSEEN = { 0.49, 0.42, 0.27 }

local root, V
local function Host() return WorldMapFrame and (WorldMapFrame.ScrollContainer or WorldMapFrame) end
local function Set() return ns.cfg and ns.cfg.replay or {} end -- shared with the campaign replay

local function Tex(parent, layer, sub, r, g, b, a)
    local t = parent:CreateTexture(nil, layer, nil, sub or 0)
    if r then t:SetColorTexture(r, g, b, a or 1) end
    return t
end

local function Tip(f, text)
    f:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(text, 1, 1, 1)
        GameTooltip:Show()
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- the film's second under the cursor
local function CursorV()
    local left = V.line:GetLeft()
    if not left then return BR.v end
    local x = GetCursorPosition() / V.line:GetEffectiveScale() - left
    return Plan.Clamp((x - 7) / (LW - 14), 0, 1) * BR.film.L
end

local function BuildBar(stage, L)
    local bar = CreateFrame("Frame", nil, stage)
    bar:SetFrameLevel(L)
    bar:SetSize(W, BAR)
    bar:SetPoint("BOTTOMLEFT", stage, "BOTTOMLEFT")
    bar:EnableMouse(true)
    Tex(bar, "BACKGROUND", 0, 0.1, 0.078, 0.05, 1):SetAllPoints(bar)
    local edge = Tex(bar, "BORDER", 0, 0.435, 0.341, 0.188)
    edge:SetPoint("TOPLEFT", bar, "TOPLEFT")
    edge:SetPoint("TOPRIGHT", bar, "TOPRIGHT")
    edge:SetHeight(2)

    local play = CreateFrame("Button", nil, bar)
    play:SetSize(30, 30)
    play:SetPoint("LEFT", bar, "LEFT", 8, 0)
    play.tri = Tex(play, "ARTWORK")
    play.tri:SetTexture(ART .. "play")
    play.tri:SetSize(26, 26)
    play.tri:SetPoint("CENTER", play, "CENTER", 2, 0)
    play.bars = {}
    for i = 1, 2 do
        local t = Tex(play, "ARTWORK", 0, 1, 0.82, 0)
        t:SetSize(6, 18)
        t:SetPoint("CENTER", play, "CENTER", i == 1 and -5 or 5, 0)
        play.bars[i] = t
    end
    play:SetScript("OnClick", function() BR.Toggle() end)
    Tip(play, "Play or pause")
    V.play = play

    -- the timeline: a mark for each moment, the colour of whose it was once
    -- it's been played and not before
    local line = CreateFrame("Frame", nil, bar)
    line:SetPoint("LEFT", bar, "LEFT", LX, 0)
    line:SetSize(LW, 40)
    line:EnableMouse(true)
    V.line, V.marks = line, {}
    local track = Tex(line, "BACKGROUND", 0, 0.047, 0.031, 0.02)
    track:SetPoint("LEFT", line, "LEFT", 7, 0)
    track:SetSize(LW - 14, 6)
    V.fill = Tex(line, "BORDER", 0, 0.64, 0.16, 0.11)
    V.fill:SetPoint("LEFT", line, "LEFT", 7, 0)
    V.fill:SetHeight(6)
    V.knob = Tex(line, "OVERLAY", 1)
    V.knob:SetTexture(C.TEX_STEP)
    V.knob:SetVertexColor(1, 0.82, 0, 1)
    V.knob:SetSize(13, 13)
    line:SetScript("OnMouseDown", function()
        BR.drag = true
        BR.SeekFilm(CursorV())
    end)
    line:SetScript("OnMouseUp", function() BR.drag = false end)
    Tip(line, "Drag to any moment")

    local right = LX + LW + 8
    V.clock = bar:CreateFontString(nil, "OVERLAY")
    V.clock:SetFont("Fonts\\FRIZQT__.TTF", 14, "OUTLINE")
    V.clock:SetPoint("LEFT", bar, "LEFT", right, 0)
    V.clock:SetTextColor(1, 1, 1, 1)

    local speed = CreateFrame("Button", nil, bar, "UIPanelButtonTemplate")
    speed:SetSize(46, 24)
    speed:SetPoint("LEFT", bar, "LEFT", right + 100, 0)
    speed:SetScript("OnClick", function()
        BR.speed = SPEEDS[BR.speed] or 1
        Set().speed = BR.speed
        speed:SetText(("%gx"):format(BR.speed))
    end)
    Tip(speed, "Speed")
    V.speed = speed

    local mine = CreateFrame("CheckButton", nil, bar, "UICheckButtonTemplate")
    mine:SetSize(24, 24)
    mine:SetPoint("LEFT", bar, "LEFT", right + 152, 0)
    local label = mine.Text or mine:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    label:SetFontObject("GameFontNormalSmall")
    label:ClearAllPoints()
    label:SetPoint("LEFT", mine, "RIGHT", 0, 1)
    label:SetText("Only mine")
    mine:SetScript("OnClick", function(self) BR.OnlyMine(self:GetChecked() and true or false) end)
    Tip(mine, "Stop only for what you did")
    V.mine = mine

    V.vol = ns.Replay.Volume(bar, right + 252)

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
    local L = ns.Replay.LEVEL -- over other addons' maps (Replay.lua)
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
    Tex(root, "BACKGROUND", 0, 0.05, 0.03, 0.02):SetAllPoints(root)
    V.stage = CreateFrame("Frame", nil, root)
    V.stage:SetPoint("TOPLEFT", root, "TOPLEFT")
    V.stage:SetFrameLevel(L + 1)
    V.view = Film.Build(V.stage, L + 2)
    BuildBar(V.stage, L + 16)
    root:SetScript("OnUpdate", function(_, dt) BR.Tick(dt) end)
    root:Hide()
    BR.root = root
    return true
end

-- The stage is 1002 wide whatever the window's size, and as high as it needs.
local function Fit()
    local w, h = root:GetSize()
    if not w or w < 10 or not h or h < 10 then w, h = W, 668 end
    V.SH = W * h / w
    V.stage:SetScale(w / W)
    V.stage:SetSize(W, V.SH)
end

local function LayMarks(f)
    for _, t in ipairs(V.marks) do t:Hide() end
    for i, m in ipairs(f.moms) do
        local t = V.marks[i] or Tex(V.line, "ARTWORK", 2)
        V.marks[i] = t
        t:SetSize(3, 16)
        t:ClearAllPoints()
        t:SetPoint("CENTER", V.line, "LEFT", 7 + (LW - 14) * m.v / f.L, 0)
        t:Show()
    end
end

function BR.Draw()
    local f = BR.film
    if not (f and V) then return end
    Fit()
    BR.u = Film.Time(f, BR.v)
    Film.Draw(V.view, f, BR.v, V.SH, Set().fx ~= false)
    local x = (LW - 14) * BR.v / f.L
    V.fill:SetWidth(max(0.5, x))
    V.knob:ClearAllPoints()
    V.knob:SetPoint("CENTER", V.line, "LEFT", 7 + x, 0)
    for i, m in ipairs(f.moms) do
        local c = m.v <= BR.v and m.tick or UNSEEN
        V.marks[i]:SetColorTexture(c[1], c[2], c[3], 1)
    end
    V.clock:SetText(Film.Clock(BR.u) .. " / " .. Film.Clock(f.P.len))
    V.play.tri:SetShown(not BR.playing)
    for _, b in ipairs(V.play.bars) do b:SetShown(BR.playing and true or false) end
end

---------------------------------------------------------------------------
-- The clock
---------------------------------------------------------------------------

function BR.Tick(dt)
    local f = BR.film
    if not (BR.active and f) then return end
    if BR.drag then
        BR.v = CursorV()
    elseif BR.playing then
        local was = BR.v
        local rate = BR.speed or 1
        BR.v = min(f.L, was + min(dt or 0, 0.1) * Plan.Held(f, was, rate, rate))
        Film.Listen(f, was, BR.v)
        if BR.v >= f.L then BR.playing = false end
    end
    BR.Draw()
end

function BR.Toggle()
    if not BR.active then return end
    if BR.v >= BR.film.L then BR.v, BR.playing = 0, true else BR.playing = not BR.playing end
    BR.Draw()
end

-- To the film's second v, or to the match's second u.
function BR.SeekFilm(v)
    if not BR.active then return end
    BR.v = Plan.Clamp(v or 0, 0, BR.film.L)
    BR.Draw()
end
function BR.Seek(u)
    if BR.active then BR.SeekFilm(Film.When(BR.film, u or 0)) end
end

-- Stop only for what you did, or for everything: the same moment.
function BR.OnlyMine(on)
    BR.onlyMine = on
    local was = BR.film
    if not (BR.active and was) then return end
    local f = Film.Full(BR.m, on)
    if BR.v >= was.over then BR.v = f.over + BR.v - was.over
    elseif BR.u > 0 then BR.v = Film.When(f, BR.u) end
    BR.film = f
    LayMarks(f)
    BR.SeekFilm(BR.v)
end

local hooked
local function Hook()
    if hooked or not WorldMapFrame then return end
    hooked = true
    WorldMapFrame:HookScript("OnHide", function() BR.Stop() end)
end

-- Play match m (BG.PlayMatch). Opens the map window over the book.
function BR.Play(m)
    local f, why = Film.Full(m, BR.onlyMine)
    if not f then ns.Print(why) return end
    if not WorldMapFrame:IsShown() then
        if InCombatLockdown() then ns.Print("open your map first; I can't do that for you in combat.") return end
        ToggleWorldMap()
    end
    if ns.Replay.active then ns.Replay.Stop() end
    if ns.Chronicle and ns.Chronicle.Hide then
        BR.fromBook = ns.Chronicle.Shown and ns.Chronicle.Shown() and true or false
        ns.Chronicle.Hide()
    end
    if not Setup() then return end
    Hook()
    BR.film, BR.m, BR.v, BR.drag = f, m, 0, false
    BR.active, BR.playing = true, true
    BR.speed = Set().speed or 2
    V.speed:SetText(("%gx"):format(BR.speed))
    V.mine:SetChecked(BR.onlyMine and true or false)
    V.vol.Load()
    LayMarks(f)
    root:Show()
    BR.Draw()
    return true
end

-- Gone at once (the map closed or changed): nothing to undo.
function BR.Stop()
    if not BR.active then return end
    BR.active, BR.playing, BR.drag = false, false, false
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
