-- Warpath: Tour
-- 3.10.2 (Joe 00:20Z Dec 20: players say the war table "isn't even
-- noticeable"; 00:37Z, 00:42Z; Joe YES 03:43Z): a first-run tour of the war
-- table. It shows once per account, ever: on a new install, or for players
-- who had Warpath before, once on the 3.10.2 update (WarpathGlobal.tour).
-- /warpath tour plays it again.
--
--  * It never starts in a fight, a dungeon, a raid or a battleground, or
--    while you're dead: it waits until those end. A fight that starts mid
--    tour puts it away, and it comes back at the same step afterwards.
--  * A hello card at the middle of the screen, at 1.5x: "Show me" flies it
--    to the war table, which flares; "Skip tour" ends it.
--  * Then 10 steps, each a card beside the box it explains, one line of
--    words, "n of 10", "Skip tour" and "Next" ("Done" on the last). Step 1
--    is VERY explicit (Joe 03:14Z): a big "THIS IS YOUR WAR TABLE" tag pinned
--    to the table, a strong flare, the card under it.
--  * Each box shows as a SAMPLE: the real frame with made-up people. Samples
--    are inert: nothing counted, no emote, no whisper, nothing saved in
--    gdb.offers, Allies or db.mugs, buttons do nothing. Real news that comes
--    meanwhile waits under the sample, and the centre cues keep quiet.
--  * On the big-moments step the card sits ABOVE the lane, never under it
--    (beside it when the screen has no room above).
local ADDON, ns = ...
local S = ns.S

local T = {}
ns.Tour = T

local gdb, cfg
ns.OnBind(function() gdb, cfg = ns.gdb, ns.cfg end)

T.W, T.GAP = 260, 14
local GOLD, GREY, RED = { 1, 0.82, 0 }, { 0.63, 0.63, 0.63 }, { 1, 0.47, 0.35 }
local DOT = "  \194\183  "

-- The made-up people the samples show (never saved anywhere).
local SAMPLE = {
    offer = function()
        return { { full = "Wreckless Dawnmere", class = "ROGUE", t = time() - 5, n = 2, lv = 36, my = 35,
            z = C_Map.GetBestMapForUnit("player"), sample = true } }
    end,
    ally = function()
        return { { st = "req", main = "tour", at = time() - 60, inst = {}, sample = true,
            chars = { tour = { n = "Thalgrim Ashveil", k = "SHAMAN", l = 38, at = time() - 60 } } } }
    end,
    nearby = function()
        return { ["Grimtusk Dawnmere"] = { short = "Grimtusk", class = "WARRIOR", lv = 36 },
                 ["Wreckless Dawnmere"] = { short = "Wreckless", class = "ROGUE", lv = 37 },
                 ["Starfall Dawnmere"] = { short = "Starfall", class = "DRUID", lv = 35 } }
    end,
    mugs = function()
        local real = ns.Mugs and ns.Mugs.Total() or 0
        return real > 0 and nil or 27   -- only when you have none yet: the strip needs a number
    end,
}

local function Flash(f, times)
    if not (f and f.SetBackdropBorderColor) then return end
    for i = 0, (times or 1) - 1 do
        C_Timer.After(i * 0.5, function()
            if not f:IsShown() then return end
            f:SetBackdropBorderColor(1, 0.84, 0.1, 1)
            C_Timer.After(0.25, function()
                if f == S.hud or f == ns.Sightings then
                    if ns.SightRefresh then ns.SightRefresh() end   -- back to the heat rule
                else
                    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
                end
            end)
        end)
    end
end

-- The steps (gen3 words, AD-passed round 3; step 1 from Joe 03:14Z).
T.STEPS = {
    { key = "table", title = "Your war table", lines = { "Your kills, deaths and grudges, live.", "Everything Warpath shows you lands here." },
      box = function() return S.hud end, explicit = true },
    { key = "mugs", title = "Mugs", lines = { "Mugs raised with friends. Hover: who." },
      box = function() return _G.WarpathMugCounter end, sample = "mugs" },
    { key = "nearby", title = "Enemies nearby", lines = { "Enemies near you. Click one to target." },
      box = function() return _G.WarpathSightings end, sample = "nearby" },
    { key = "sight", title = "A grudge in sight", lines = { "Someone you hold a grudge on is close." },
      box = function() return _G.WarpathGrudgeSight end, sample = "sight" },
    { key = "offer", title = "Hold a grudge?", lines = { "Someone killed you. Mark them, or not." },
      box = function() return _G.WarpathGrudgeOffer end, sample = "offer" },
    { key = "mugoffer", title = "Raise a mug?", lines = { "A friend did well. Send them a mug." },
      box = function() return _G.WarpathMugOffer end, sample = "mugoffer" },
    { key = "mugarrive", title = "A mug for you", lines = { "A friend sent you a mug. Send one back." },
      box = function() return _G.WarpathMugArrive end, sample = "mugarrive" },
    { key = "ally", title = "Ally request", lines = { "Another guild asks to be your allies." },
      box = function() return _G.WarpathAllyAsk end, sample = "ally" },
    { key = "big", title = "Big moments", lines = { "Multi-kills and streaks show up here." },
      box = function() return _G.WarpathBigText end, sample = "big", above = true },
    { key = "move", title = "Move anything", lines = { "Drag any box. Ctrl + mouse wheel to resize." },
      box = function() return S.hud end, moveCue = true },
}
T.N = #T.STEPS

local run   -- { step (0: the hello), paused, hudWas, manual }

function T.Active() return run ~= nil and not run.paused end
function T.Step() return run and run.step or nil end

-- The sample a box should show now, or nil (Hud.lua, Gesture.lua ask).
function T.Sample(kind)
    if not run or run.paused then return nil end
    local st = T.STEPS[run.step]
    if not st or st.sample ~= kind then return nil end
    local f = SAMPLE[kind]
    return f and f() or nil
end

---------------------------------------------------------------------------
-- The card, the step 1 tag, the pointer
---------------------------------------------------------------------------
local card, tag

local function Backdrop(f, edge)
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.94)
    f:SetBackdropBorderColor(1, 0.82, 0, edge or 1)
end

-- a gold point on one side of a frame, toward what it explains
local function Pointer(f)
    local p = CreateFrame("Frame", nil, f)
    p:SetSize(16, 16)
    p:SetFrameLevel(math.max(0, (f:GetFrameLevel() or 1) - 1))
    local t = p:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    t:SetAllPoints()
    if t.SetRotation then pcall(t.SetRotation, t, math.pi / 4) end
    p.t = t
    p:Hide()
    f.pointer = p
    return p
end

local function Point(f, side)
    local p = f.pointer
    p:ClearAllPoints()
    if side == "left" then p:SetPoint("CENTER", f, "LEFT", 2, 0)
    elseif side == "right" then p:SetPoint("CENTER", f, "RIGHT", -2, 0)
    elseif side == "down" then p:SetPoint("CENTER", f, "BOTTOM", 0, 2)
    else p:Hide() return end
    p:Show()
end

local function Button(parent, label, w)
    local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
    b:SetSize(w, 22)
    b:SetText(label)
    return b
end

local function CreateCard()
    card = CreateFrame("Frame", "WarpathTourCard", UIParent, "BackdropTemplate")
    card:SetFrameStrata("DIALOG")
    card:SetClampedToScreen(true)
    card:EnableMouse(true)
    card:SetSize(T.W, 90)
    Backdrop(card)
    card.new = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    card.new:SetPoint("TOPLEFT", 14, -15)
    card.new:SetTextColor(unpack(RED))
    card.new:SetText("NEW")
    card.title = card:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    card.title:SetJustifyH("LEFT")
    card.sample = card:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    card.sample:SetPoint("TOPRIGHT", -14, -15)
    card.sample:SetTextColor(unpack(RED))
    card.sample:SetText("SAMPLE")
    card.lines = {}
    for i = 1, 3 do
        local fs = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", 14, -36 - (i - 1) * 16)
        fs:SetWidth(T.W - 28)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        card.lines[i] = fs
    end
    card.n = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.n:SetPoint("BOTTOMLEFT", 14, 15)
    card.n:SetTextColor(unpack(GREY))
    card.next = Button(card, "Next", 76)
    card.next:SetPoint("BOTTOMRIGHT", -12, 10)
    card.skip = Button(card, "Skip tour", 84)
    card.skip:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
    card.skip:SetScript("OnClick", function() T.Finish("skipped") end)
    card.next:SetScript("OnClick", function() T.Next() end)
    Pointer(card)
    card:Hide()
    -- step 1's tag: "THIS IS YOUR / WAR TABLE", in the game's own Friz
    tag = CreateFrame("Frame", "WarpathTourTag", UIParent, "BackdropTemplate")
    tag:SetFrameStrata("DIALOG")
    tag:SetClampedToScreen(true)
    Backdrop(tag)
    tag.small = tag:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    tag.small:SetPoint("TOPLEFT", 18, -14)
    tag.small:SetText("THIS IS YOUR")
    tag.small:SetTextColor(1, 1, 1)
    tag.big = tag:CreateFontString(nil, "ARTWORK", "GameFontNormalHuge")
    tag.big:SetPoint("TOPLEFT", tag.small, "BOTTOMLEFT", 0, -2)
    do
        local font, _, flags = GameFontNormalHuge:GetFont()
        if font then
            pcall(tag.small.SetFont, tag.small, font, 20, flags)
            pcall(tag.big.SetFont, tag.big, font, 40, flags)
        end
    end
    tag.big:SetText("WAR TABLE")
    tag.big:SetTextColor(unpack(GOLD))
    Pointer(tag)
    tag:Hide()
end

-- The card is as wide as its longest line (the client's Friz runs up to 7%
-- wider than the mock's stand-in, so leave that much room), 260 to 360.
local function Fit()
    local w = 0
    for _, fs in ipairs(card.lines) do
        if fs:IsShown() then
            fs:SetWidth(0)
            w = math.max(w, fs:GetStringWidth() or 0)
        end
    end
    w = math.max(T.W, math.min(360, math.ceil(w * 1.07) + 28))
    card:SetWidth(w)
    for _, fs in ipairs(card.lines) do fs:SetWidth(w - 28) end
end

local function Fill(i)
    local st = T.STEPS[i]
    card.new:Hide()
    card.title:ClearAllPoints()
    card.title:SetPoint("TOPLEFT", 14, -12)
    card.title:SetText(st.title)
    card.sample:SetShown(st.sample ~= nil and st.sample ~= "mugs")
    for j, fs in ipairs(card.lines) do fs:SetText(st.lines[j] or "") fs:SetShown(st.lines[j] ~= nil) end
    card.n:SetText(i .. " of " .. T.N)
    card.next:SetText(i == T.N and "Done" or "Next")
    card:SetHeight(36 + #st.lines * 16 + 6 + 36)
    Fit()
end

local function FillHello()
    card.new:Show()
    card.title:ClearAllPoints()
    card.title:SetPoint("LEFT", card.new, "RIGHT", 6, 0)
    card.title:SetText("Warpath war table")
    card.sample:Hide()
    local words = { "Warpath keeps your fights, grudges", "and mugs on a small table on screen.", "|cffa1a1a1A quick tour, " .. T.N .. " short steps.|r" }
    for j, fs in ipairs(card.lines) do fs:SetText(words[j]) fs:Show() end
    card.n:SetText("")
    card.next:SetText("Show me")
    card:SetHeight(36 + 3 * 16 + 6 + 36)
    Fit()
end

---------------------------------------------------------------------------
-- Where the card goes
---------------------------------------------------------------------------
-- A box's rect where it ends up: a box still sliding in (HudBoxes.lua) is
-- measured at its place, not where the slide has it now (raid6: the card
-- went by a box mid-slide and landed on the war table).
local function ScreenRect(f)
    local r
    if ns.Boxes and ns.Boxes.Rect then r = ns.Boxes.Rect(f)
    else
        local l, t, rr, b = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
        if l and t and rr and b then r = { l, t, rr, b } end
    end
    if r and ns.Boxes and ns.Boxes.SlideDx then
        local dx = ns.Boxes.SlideDx(f) * ((ns.Boxes.K and ns.Boxes.K(f)) or 1)
        if dx ~= 0 then r = { r[1] - dx, r[2], r[3] - dx, r[4] } end
    end
    return r
end

-- Every HUD box up now, but `skip` (the tour's own card and tag go in as
-- they're placed).
T.BOXES = { "WarpathHUD", "WarpathMugCounter", "WarpathGrudgeOffer", "WarpathAllyAsk", "WarpathSightings",
    "WarpathGrudgeSight", "WarpathMugOffer", "WarpathMugArrive", "WarpathTourTag" }
local function Taken(skip)
    local out = {}
    for _, n in ipairs(T.BOXES) do
        local f = _G[n]
        if f and f ~= skip and f:IsShown() then
            local r = ScreenRect(f)
            if r then out[#out + 1] = r end
        end
    end
    return out
end
T.Taken = Taken

local function Hits(x, top, w, h, rects)
    for _, r in ipairs(rects) do
        if x < r[3] + T.GAP and x + w + T.GAP > r[1] and top > r[4] - T.GAP and top - h - T.GAP < r[2] then return r end
    end
end

-- Clear of every box: step right (or left) past whatever it lands on; if a
-- side runs off the screen, the other side; failing both, under everything.
local function Clear(f, x, top, right)
    local w, h = f:GetWidth(), f:GetHeight()
    local sw = UIParent:GetWidth() or 1920
    local rects = Taken(f)
    for _, side in ipairs({ right, not right }) do
        local cx = x
        if side ~= right then cx = right and (x - 2 * T.GAP - w) or (x + 2 * T.GAP + w) end
        for _ = 1, #rects + 1 do
            local r = Hits(cx, top, w, h, rects)
            if not r then
                if cx >= 0 and cx + w <= sw then return cx, top, side end
                break
            end
            cx = side and (r[3] + T.GAP) or (r[1] - T.GAP - w)
        end
    end
    local low = top
    for _, r in ipairs(rects) do low = math.min(low, r[4] - T.GAP) end
    return x, low, right
end
T.Clear = Clear

local function Put(f, x, top)   -- f's top-left, in screen units
    local k = (ns.Boxes and ns.Boxes.K(f)) or 1
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / k, top / k)
end

-- beside a box: right of it when there's room, else left; level with its middle
local function Beside(f, box, top)
    local r = box and ScreenRect(box)
    if not r then
        f:ClearAllPoints()
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        Point(f, nil)
        return
    end
    local w, h = f:GetWidth(), f:GetHeight()
    local sw = UIParent:GetWidth() or 1920
    local right = r[3] + T.GAP + w <= sw
    local x = right and (r[3] + T.GAP) or (r[1] - T.GAP - w)
    local y = top or ((r[2] + r[4]) / 2 + h / 2)
    local side
    x, y, side = Clear(f, x, y, right)
    Put(f, x, y)
    Point(f, side and "left" or "right")
end

local function Place(i)
    local st = T.STEPS[i]
    local box = st.box()
    tag:Hide()
    if st.explicit then
        tag:SetSize(math.max(tag.big:GetStringWidth() or 0, tag.small:GetStringWidth() or 0) + 36, 92)
        local r = box and ScreenRect(box)
        Beside(tag, box, r and r[2])
        tag:Show()
        local tr = ScreenRect(tag)
        if tr then
            local x, y = Clear(card, tr[1], tr[4] - 8, true)
            Put(card, x, y)
            Point(card, nil)
        end
        return
    end
    if st.above then
        -- above the lane: its band is BAND_H tall about the title
        local y = ns.Overlay.LaneY(64)
        local top = (UIParent:GetHeight() or 768)
        local cardTop = top + y + 32 + 14 + card:GetHeight()
        if cardTop <= top - 4 then
            card:ClearAllPoints()
            card:SetPoint("BOTTOM", UIParent, "TOP", 0, y + 32 + 14)
            Point(card, "down")
        else
            -- no room above on this screen: beside the band, never under it
            card:ClearAllPoints()
            card:SetPoint("LEFT", box or UIParent, box and "TOPRIGHT" or "CENTER", T.GAP, -24)
            Point(card, "left")
        end
        return
    end
    Beside(card, box)
end

---------------------------------------------------------------------------
-- Samples: put up the step's, put away the last one's
---------------------------------------------------------------------------
local function Refresh()
    if ns.GrudgeOfferRefresh then ns.GrudgeOfferRefresh() end
    if ns.AllyAskRefresh then ns.AllyAskRefresh() end
    if ns.SightRefresh then ns.SightRefresh() end
    if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
end

local function PutAway()
    local G = ns.Gesture
    for _, n in ipairs({ "WarpathMugOffer", "WarpathMugArrive" }) do
        local f = _G[n]
        if f and f.sample then
            f:SetScript("OnUpdate", nil)
            f.phase, f.sample = nil, nil
            f:Hide()
            f:SetAlpha(1)
        end
    end
    local fly = _G.WarpathMugFly
    if fly and fly:IsShown() then fly:Hide() end
    if G then G.hidePip = nil end
    local sight = _G.WarpathGrudgeSight
    if sight and sight.info and sight.info.sample then
        if ns.Boxes then ns.Boxes.Unslide(sight, false) else sight:Hide() end
    end
    if run and run.big then ns.Overlay.Hide() run.big = nil end
    if run and run.lit and S.hud then run.lit = nil end
end

local function PutUp(i)
    local st = T.STEPS[i]
    local G = ns.Gesture
    Refresh()   -- the sample boxes (offer, ally, nearby, mugs) come from T.Sample
    if st.sample == "sight" and ns.GrudgeSight then
        ns.GrudgeSight.Show("Grimtusk Dawnmere", { class = "WARRIOR", t = time() - 20, place = ns.GrudgeSight.Place(),
            record = { deaths = 3, kills = 1, class = "WARRIOR" } })
    elseif st.sample == "mugoffer" and G then
        G.Offer({ name = "Thokk", class = "WARRIOR" }, "Thokk just hit level 40", 1, "level", "40", true)
    elseif st.sample == "mugarrive" and G then
        G.Arrive({ name = "Thokk", class = "WARRIOR" }, "for your first dungeon", false, 1, "first", "dungeon", true)
    elseif st.sample == "big" then
        local f = ns.faction or {}
        ns.Overlay.Show({ title = "DOUBLE KILL", sub = "Wreckless" .. DOT .. "2 without dying", r = f.r, g = f.g, b = f.b, hold = 3600 })
        run.big = true
    end
    if st.moveCue and S.hud then
        S.hud:SetBackdropBorderColor(1, 0.92, 0.45, 1)   -- the hover's move cue (HudBoxes.lua)
        run.lit = true
    end
end

---------------------------------------------------------------------------
-- Running it
---------------------------------------------------------------------------
local function Busy()
    if InCombatLockdown and InCombatLockdown() then return "fight" end
    if S.inInstance then return "instance" end
    if UnitIsDeadOrGhost and UnitIsDeadOrGhost("player") then return "dead" end
    if not S.hud then return "loading" end
    return nil
end
T.Busy = Busy

local function Show(i)
    run.step = i
    PutAway()
    if i == 0 then
        card:SetScale(1.5)
        FillHello()
        card:ClearAllPoints()
        card:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
        Point(card, nil)
        tag:Hide()
        card:Show()
        return
    end
    card:SetScale(1)
    Fill(i)
    PutUp(i)
    card:Show()
    Place(i)
    -- a box that comes a moment later (the mug lands first): placed again once it's up
    if run.wait then run.wait:Cancel() run.wait = nil end
    local later = T.STEPS[i].box()
    if later and not later:IsShown() and C_Timer and C_Timer.NewTicker then
        local tries = 0
        run.wait = C_Timer.NewTicker(0.1, function(tk)
            tries = tries + 1
            if not run or run.step ~= i or run.paused or tries > 40 then tk:Cancel() return end
            if later:IsShown() then tk:Cancel() if run.wait == tk then run.wait = nil end Place(i) end
        end)
    end
    local box = T.STEPS[i].box()
    if box and box ~= _G.WarpathBigText then Flash(box, T.STEPS[i].explicit and 3 or 1) end
end
T.Show = Show

-- "Show me": the hello card flies to its place beside the war table (0.3 s),
-- the table flares as it lands.
local FLY = 0.3
local function FlyIn()
    local fromK = 1.5
    local fl, ft = card:GetLeft(), card:GetTop()
    Show(1)
    local tl, tt = card:GetLeft(), card:GetTop()
    if not (fl and ft and tl and tt) or not card.SetScript then return end
    local fx, fy = fl * fromK, ft * fromK
    local t = 0
    card:SetScript("OnUpdate", function(self, el)
        t = t + el
        local u = math.min(1, t / FLY)
        local e = 1 - (1 - u) ^ 3
        local k = fromK + (1 - fromK) * e
        self:SetScale(k)
        self:ClearAllPoints()
        self:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", (fx + (tl - fx) * e) / k, (fy + (tt - fy) * e) / k)
        if u >= 1 then
            self:SetScript("OnUpdate", nil)
            self:SetScale(1)
            Place(run.step)
        end
    end)
end

function T.Next()
    if not run then return end
    if run.step == 0 then FlyIn() return end
    if run.step >= T.N then T.Finish("done") return end
    Show(run.step + 1)
end

-- The tour's end: done, skipped, or put away for good. Seen = never again
-- by itself (only /warpath tour).
function T.Finish(how)
    if not run then return end
    local was = run
    PutAway()
    run = nil
    if card then card:SetScript("OnUpdate", nil) card:Hide() card:SetScale(1) end
    if tag then tag:Hide() end
    if S.hud and was.hudWas == false then S.hud:Hide() end
    if gdb then gdb.tour = { seen = ns.VERSION, at = time(), how = how } end
    Refresh()
    if ns.Boxes then ns.Boxes.Relayout() end
end

-- A fight, a dungeon or a death: put away, and back at the same step after.
function T.Pause()
    if not run or run.paused then return end
    PutAway()
    run.paused = true
    if card then card:SetScript("OnUpdate", nil) card:Hide() end
    if tag then tag:Hide() end
    Refresh()
end

function T.Resume()
    if not run or not run.paused or Busy() then return end
    run.paused = nil
    if S.hud and not S.hud:IsShown() then S.hud:Show() end
    Show(run.step)
end

-- manual: /warpath tour (it says why it waits)
function T.Start(manual)
    if run then T.Finish("restarted") end
    if not card then CreateCard() end
    local why = Busy()
    run = { step = 0, manual = manual, hudWas = S.hud and S.hud:IsShown() }
    if why then
        run.paused = true
        if manual then ns.Print("the war table tour starts as soon as " .. (why == "fight" and "this fight ends."
            or why == "instance" and "you're back outside." or why == "dead" and "you're back on your feet." or "the war table is up.")) end
        return
    end
    if S.hud and not S.hud:IsShown() then S.hud:Show() end   -- a table switched off shows for the tour
    Show(0)
end

-- Once per account: never seen (a new install, or the 3.10.2 update).
-- AUTO: the test harness turns the by-itself start off (harness.py); the
-- Tour tests turn it back on.
T.AUTO = true
function T.Due() return T.AUTO and type(gdb) == "table" and gdb.tour == nil end

function T.Maybe()
    if run then T.Resume() return end
    if not T.Due() or not S.ready or Busy() then return end
    T.Start(false)
end

do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_ALIVE" }) do ev:RegisterEvent(e) end
    ev:SetScript("OnEvent", function(_, e)
        if not gdb then return end
        if e == "PLAYER_REGEN_DISABLED" or e == "PLAYER_DEAD" then T.Pause() return end
        -- after a fight, a load or a zone: give the client a moment (the instance flag, the table)
        C_Timer.After(e == "PLAYER_ENTERING_WORLD" and 12 or 2, function()
            if run and Busy() then T.Pause() return end
            T.Maybe()
        end)
    end)
    T.events = ev
end
