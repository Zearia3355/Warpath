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
--  * Then the steps, each a card beside the box it explains, one line of
--    words, "n of 12", "Skip tour" and "Next" ("Done" on the last). Step 1
--    is VERY explicit (Joe 03:14Z): a big "THIS IS YOUR WAR TABLE" tag pinned
--    to the table, a strong flare, the card under it.
--  * Each box shows as a SAMPLE: the real frame with made-up people. Samples
--    are inert: nothing counted, no emote, no whisper, nothing saved in
--    db.hunt, Allies or db.mugs, buttons do nothing. Real news that comes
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
    ally = function()
        return { { st = "req", main = "tour", at = time() - 60, inst = {}, sample = true,
            chars = { tour = { n = "Thalgrim Ashveil", k = "SHAMAN", l = 38, at = time() - 60 } } } }
    end,
    nearby = function()
        return { ["Grimtusk Dawnmere"] = { short = "Grimtusk", class = "WARRIOR", lv = 36 },
                 ["Wreckless Dawnmere"] = { short = "Wreckless", class = "ROGUE", lv = 37, killed = 2 },
                 ["Starfall Dawnmere"] = { short = "Starfall", class = "DRUID", lv = 35 } }
    end,
    mugs = function()
        local real = ns.Mugs and ns.Mugs.Total() or 0
        return real > 0 and nil or 27   -- only when you have none yet: the strip needs a number
    end,
    rolls = function()
        local now = GetTime and GetTime() or 0
        return {
            {
                id = -1, sample = true, name = "Mantle of Doan", quality = 3,
                icon = "Interface\\Icons\\INV_Shoulder_12",
                started = now - 45, done = true, allPassed = false,
                winner = "Thalgrim Ashveil", wclass = "SHAMAN",
                players = {
                    thalgrim  = { name = "Thalgrim Ashveil",   class = "SHAMAN",  choice = "need",  roll = 83, isWinner = true },
                    wreckless = { name = "Wreckless Dawnmere", class = "ROGUE",   choice = "greed", roll = 61, isWinner = false },
                    starfall  = { name = "Starfall Dawnmere",  class = "DRUID",   choice = "pass",  roll = nil, isWinner = false },
                },
            },
            {
                id = -2, sample = true, name = "Scarlet Leggings", quality = 3,
                icon = "Interface\\Icons\\INV_Pants_03",
                started = now - 120, done = true, allPassed = false,
                winner = "Starfall Dawnmere", wclass = "DRUID",
                players = {
                    starfall  = { name = "Starfall Dawnmere",  class = "DRUID",   choice = "greed", roll = 94, isWinner = true },
                    thalgrim  = { name = "Thalgrim Ashveil",   class = "SHAMAN",  choice = "greed", roll = 42, isWinner = false },
                    wreckless = { name = "Wreckless Dawnmere", class = "ROGUE",   choice = "pass",  roll = nil, isWinner = false },
                },
            },
        }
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

-- The steps (step 1 from Joe 03:14Z; expanded to cover left/right click HUD,
-- zone stats, grudge button, loot & rolls + multi-box layout, interactive
-- samples, and big moments).
T.STEPS = {
    { key = "table", title = "Your war table", lines = { "Your kills, deaths and grudges, live.", "Everything Warpath shows you lands here." },
      box = function() return S.hud end, explicit = true },
    { key = "hudclick", title = "Click & right-click", lines = { "Left-click the War Table to open Chronicle.", "Right-click it to open the menu." },
      box = function() return S.hud end, focus = true, req = "hudclick" },
    { key = "mugs", title = "Mugs", lines = { "Mugs raised with friends. Hover to see who." },
      box = function() return _G.WarpathMugPip end, sample = "mugs", fromAbove = true, focus = true,
      req = "mugs", prompt = "Hover the mug icon on the War Table" },
    { key = "zone", title = "Zone stats", lines = { "Zone kills:deaths and standing bars.", "Hover: who fought. Click: My Lands." },
      box = function() return S.hud and S.hud.zoneRow end, focus = true,
      req = "zone", prompt = "Hover the zone stats row" },
    { key = "grudgebtn", title = "Grudge button", lines = { "Target a player, click to hold or forgive.", "Right-click: open Friends & Foes." },
      box = function() return S.hud and S.hud.grudgeBtn end, focus = true },
    { key = "lootrolls", title = "Loot & rolls", lines = { "Hover Loot for value. Click Rolls for", "Who Rolled What." },
      box = function() return S.hud and S.hud.rollRow end, focus = true, avoidRolls = true, sampleRolls = true,
      req = "lootrolls", prompt = "Click 'Rolls' on the War Table" },
    { key = "layout", title = "Move, resize & collapse", lines = { "Drag, resize and scale any Warpath box", "independently (try War Table or Rolls):" },
      box = function() return S.hud end, avoidRolls = true, preferAbove = true, sampleRolls = true, openRolls = true, moveCue = true, chrome = true,
      req = "layout" },
    { key = "nearby", title = "Enemies nearby", lines = { "Enemies near you. Click one to target.", "Red: they killed you in the last hour." },
      box = function() return _G.WarpathSightings end, sample = "nearby", focus = true,
      req = "nearby", prompt = "Click an enemy name in the list" },
    { key = "mugoffer", title = "Raise a mug?", lines = { "A friend did well. Send them a mug." },
      box = function() return _G.WarpathMugOffer end, sample = "mugoffer", below = true, focus = true,
      req = "mugoffer", prompt = "Click 'Raise a mug' or 'Not now'" },
    { key = "mugarrive", title = "A mug for you", lines = { "A friend sent you a mug. Send one back." },
      box = function() return _G.WarpathMugArrive end, focusTarget = function() return _G.WarpathMugArrive and _G.WarpathMugArrive.back end,
      sample = "mugarrive", below = true, focus = true,
      req = "mugarrive", prompt = "Click 'Raise back' on the mug box" },
    { key = "ally", title = "Ally request", lines = { "Another guild asks to be your allies." },
      box = function() return _G.WarpathAllyAsk end, sample = "ally", focus = true,
      req = "ally", prompt = "Click 'Accept' or 'Decline'" },
    { key = "big", title = "Big moments", lines = { "Multi-kills and streaks show up here." },
      box = function() return _G.WarpathBigText end, sample = "big", above = true },
}
T.N = #T.STEPS

-- 3.10.6: on a table that counts quests and creatures, the same steps with
-- its own words, without the grudge button and the multi-kills.
do
    local WORDS = {
        table = { "Your quests, creatures and miles, live.", "Everything Warpath shows you lands here." },
        zone = { "Quests and creatures here, all time.", "Hover: more. Click: My Travels." },
    }
    local DROP = { grudgebtn = true, big = true }
    local function Copy(list, pve)
        local out = {}
        for _, st in ipairs(list) do
            if not (pve and DROP[st.key]) then
                local c = st
                if pve and WORDS[st.key] then
                    c = {}
                    for k, v in pairs(st) do c[k] = v end
                    c.lines = WORDS[st.key]
                end
                out[#out + 1] = c
            end
        end
        return out
    end
    T.ALL = { pvp = T.STEPS, pve = Copy(T.STEPS, true) }
end
local function PickSteps()
    T.pve = ns.Screen and ns.Screen.PveTable() or false
    T.STEPS = T.ALL[T.pve and "pve" or "pvp"]
    T.N = #T.STEPS
end

local run   -- { step, paused, hudWas, collapsedWas, lockedWas, manual, done, hudClick, layoutDone, openedRolls }

function T.Active() return run ~= nil and not run.paused end
function T.Step() return run and run.step or nil end
function T.CanAdvance()
    if not run or run.paused then return false end
    local i = run.step
    if not i or i == 0 then return true end
    local st = T.STEPS[i]
    if not st or not st.req then return true end
    return run.done and run.done[i] == true
end

function T.SampleRolls()
    if not run or run.paused then return nil end
    local st = T.STEPS[run.step]
    if not st or not st.sampleRolls then return nil end
    return SAMPLE.rolls()
end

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
local card, tag, focusFrame, fakeTarget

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

local function Point(f, side, xOff)
    local p = f.pointer
    p:ClearAllPoints()
    if side == "left" then p:SetPoint("CENTER", f, "LEFT", 2, 0)
    elseif side == "right" then p:SetPoint("CENTER", f, "RIGHT", -2, 0)
    elseif side == "down" then
        if xOff then p:SetPoint("CENTER", f, "BOTTOMLEFT", xOff, 2)
        else p:SetPoint("CENTER", f, "BOTTOM", 0, 2) end
    elseif side == "up" then
        if xOff then p:SetPoint("CENTER", f, "TOPLEFT", xOff, -2)
        else p:SetPoint("CENTER", f, "TOP", 0, -2) end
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
    for i = 1, 4 do
        local fs = card:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
        fs:SetPoint("TOPLEFT", 14, -36 - (i - 1) * 16)
        fs:SetWidth(T.W - 28)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        card.lines[i] = fs
    end
    -- Highlighted callout strip for required interactions (amber while pending, green when done)
    local tb = CreateFrame("Frame", nil, card)
    tb:SetPoint("TOPLEFT", 12, -70)
    tb:SetPoint("TOPRIGHT", -12, -70)
    tb:SetHeight(24)
    tb.bg = tb:CreateTexture(nil, "BACKGROUND")
    tb.bg:SetAllPoints()
    tb.bg:SetColorTexture(0.14, 0.10, 0.03, 0.90)
    tb.bar = tb:CreateTexture(nil, "ARTWORK")
    tb.bar:SetPoint("TOPLEFT", 0, 0)
    tb.bar:SetPoint("BOTTOMLEFT", 0, 0)
    tb.bar:SetWidth(3)
    tb.bar:SetColorTexture(1, 0.82, 0.10, 1)
    tb.lines = {}
    for i = 1, 2 do
        local fs = tb:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
        fs:SetPoint("TOPLEFT", 9, -5 - (i - 1) * 15)
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        tb.lines[i] = fs
    end
    tb:Hide()
    card.taskBox = tb
    card.n = card:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    card.n:SetPoint("BOTTOMLEFT", 14, 15)
    card.n:SetTextColor(unpack(GREY))
    card.next = Button(card, "Next", 64)
    card.next:SetPoint("BOTTOMRIGHT", -12, 10)
    card.prev = Button(card, "Back", 56)
    card.prev:SetPoint("RIGHT", card.next, "LEFT", -4, 0)
    card.prev:SetScript("OnClick", function() T.Prev() end)
    card.prev:Hide()
    card.skip = Button(card, "Skip tour", 74)
    card.skip:SetPoint("RIGHT", card.prev, "LEFT", -4, 0)
    card.replay = Button(card, "Replay", 58)
    card.replay:SetPoint("RIGHT", card.skip, "LEFT", -4, 0)
    card.replay:SetScript("OnClick", function() if run and run.step and run.step > 0 then T.Show(run.step) end end)
    card.replay:Hide()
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

-- The card is as wide as its longest line, task box, or bottom button row
-- (the client's Friz runs up to 7% wider than the mock's stand-in).
local function Fit()
    local w = 0
    for _, fs in ipairs(card.lines) do
        if fs:IsShown() then
            fs:SetWidth(0)
            w = math.max(w, fs:GetStringWidth() or 0)
        end
    end
    if card.taskBox and card.taskBox:IsShown() then
        for _, fs in ipairs(card.taskBox.lines) do
            if fs:IsShown() then
                fs:SetWidth(0)
                w = math.max(w, (fs:GetStringWidth() or 0) + 18)
            end
        end
    end
    local nW = (card.n and card.n:GetText() and card.n:GetText() ~= "") and math.max(48, card.n:GetStringWidth() or 48) or 0
    local btnW = (card.next and card.next:GetWidth() or 64) + 12
    if card.prev and card.prev:IsShown() then btnW = btnW + (card.prev:GetWidth() or 56) + 4 end
    if card.skip and card.skip:IsShown() then btnW = btnW + (card.skip:GetWidth() or 74) + 4 end
    if card.replay and card.replay:IsShown() then btnW = btnW + (card.replay:GetWidth() or 58) + 4 end
    local minW = math.max(T.W, (nW > 0 and (14 + nW + 10) or 14) + btnW)
    w = math.max(minW, math.min(430, math.ceil(w * 1.07) + 28))
    card:SetWidth(w)
    for _, fs in ipairs(card.lines) do fs:SetWidth(w - 28) end
    if card.taskBox then
        for _, fs in ipairs(card.taskBox.lines) do fs:SetWidth(w - 42) end
    end
end

local LAYOUT_KEYS = { "move", "resize", "rescale", "collapse", "uncollapse" }
local function NextLayoutTask()
    local ld = run and run.layoutDone or {}
    for _, k in ipairs(LAYOUT_KEYS) do
        if not ld[k] then return k end
    end
    return nil
end

local function ItemTag(done, active, label)
    if done then return "|cff40ff40[OK] " .. label .. "|r" end
    if active then return "|cffffd100[>] " .. label .. "|r" end
    return "|cffa1a1a1[ ] " .. label .. "|r"
end

local function TaskLines(i)
    local st = T.STEPS[i]
    if not (st and st.req) then return nil, false end
    local done = run and run.done and run.done[i] and true or false
    if done then
        return { "|cff40ff40[OK] Done!|r |cffa8f0a8Click Next to continue.|r" }, true
    end
    if st.req == "hudclick" then
        local hc = run and run.hudClick or {}
        local l = ItemTag(hc.left, not hc.left, "Left-click War Table")
        local r = ItemTag(hc.right, hc.left and not hc.right, "Right-click War Table")
        return { l .. "   " .. r }, false
    end
    if st.req == "layout" then
        local ld = run and run.layoutDone or {}
        local cur = NextLayoutTask()
        local r1 = ItemTag(ld.move, cur == "move", "Drag a box") .. "  ·  "
            .. ItemTag(ld.resize, cur == "resize", "Resize corner") .. "  ·  "
            .. ItemTag(ld.rescale, cur == "rescale", "Ctrl+wheel scale")
        -- collapse and expand are one connected task: collapse, then expand back
        local r2
        if ld.uncollapse then
            r2 = ItemTag(true, false, "Collapse (-) then expand (+)")
        elseif ld.collapse then
            r2 = "|cff40ff40[OK] Collapsed|r  |cffffd100->  [>] Now click + to expand it again|r"
        else
            r2 = ItemTag(false, cur == "collapse", "Collapse (-) then expand (+)")
        end
        return { r1, r2 }, false
    end
    return { "|cffffd100[>] DO THIS:|r |cffffffff" .. (st.prompt or "Try interacting to continue") .. "|r" }, false
end

local UpdateFocus -- forward declaration
local function RefreshStatus()
    if not (run and card and run.step and run.step > 0) then return end
    local i = run.step
    local st = T.STEPS[i]
    if not st then return end
    local tlines, isDone = TaskLines(i)
    local tb = card.taskBox
    local bodyH = 36 + #st.lines * 16
    if tlines and tb then
        local th = 10 + #tlines * 15
        tb:ClearAllPoints()
        tb:SetPoint("TOPLEFT", 12, -(bodyH + 4))
        tb:SetPoint("TOPRIGHT", -12, -(bodyH + 4))
        tb:SetHeight(th)
        if isDone then
            tb.bg:SetColorTexture(0.06, 0.16, 0.07, 0.92)
            tb.bar:SetColorTexture(0.25, 0.95, 0.30, 1)
        else
            tb.bg:SetColorTexture(0.14, 0.10, 0.03, 0.92)
            tb.bar:SetColorTexture(1, 0.82, 0.10, 1)
        end
        for j, fs in ipairs(tb.lines) do
            fs:SetText(tlines[j] or "")
            fs:SetShown(tlines[j] ~= nil)
        end
        tb:Show()
        card:SetHeight(bodyH + 4 + th + 10 + 32)
    else
        if tb then tb:Hide() end
        card:SetHeight(bodyH + 6 + 36)
    end
    if card.next then card.next:SetEnabled(T.CanAdvance()) end
    Fit()
    if UpdateFocus then UpdateFocus(i) end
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
    card.next:SetWidth(64)
    card.next:SetText(i == T.N and "Done" or "Next")
    card.next:SetEnabled(T.CanAdvance())
    card.prev:Show()
    card.prev:SetEnabled(i > 1)
    card.prev:ClearAllPoints()
    card.prev:SetPoint("RIGHT", card.next, "LEFT", -4, 0)
    card.skip:ClearAllPoints()
    card.skip:SetPoint("RIGHT", card.prev, "LEFT", -4, 0)
    if card.replay then
        card.replay:ClearAllPoints()
        card.replay:SetPoint("RIGHT", card.skip, "LEFT", -4, 0)
        card.replay:Hide()
    end
    RefreshStatus()
end

local function FillHello()
    card.new:Show()
    card.title:ClearAllPoints()
    card.title:SetPoint("LEFT", card.new, "RIGHT", 6, 0)
    card.title:SetText("Warpath war table")
    card.sample:Hide()
    card.prev:Hide()
    if card.taskBox then card.taskBox:Hide() end
    if card.replay then card.replay:Hide() end
    local words = { T.pve and "Warpath keeps your quests, creatures" or "Warpath keeps your fights, grudges", "and mugs on a small table on screen.", "|cffa1a1a1A quick tour, " .. T.N .. " short steps.|r" }
    for j, fs in ipairs(card.lines) do fs:SetText(words[j] or "") fs:SetShown(words[j] ~= nil) end
    card.n:SetText("")
    card.next:SetWidth(78)
    card.next:SetText("Show me")
    card.next:SetEnabled(true)
    card.skip:ClearAllPoints()
    card.skip:SetPoint("RIGHT", card.next, "LEFT", -6, 0)
    card:SetHeight(36 + 3 * 16 + 6 + 36)
    Fit()
end

---------------------------------------------------------------------------
-- Where the card goes
---------------------------------------------------------------------------
-- A pulsing gold beacon highlighting the exact control the player should interact with.
local function EnsureFocus()
    if focusFrame then return focusFrame end
    local f = CreateFrame("Frame", "WarpathTourFocus", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(false)
    f:SetBackdrop({
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        edgeSize = 12,
        insets = { left = 2, right = 2, top = 2, bottom = 2 },
    })
    f:SetBackdropBorderColor(1, 0.84, 0.1, 0.95)
    local bg = f:CreateTexture(nil, "BACKGROUND")
    bg:SetColorTexture(1, 0.82, 0, 0.14)
    bg:SetAllPoints()
    f.bg = bg
    f.t = 0
    f:SetScript("OnUpdate", function(self, el)
        if self.target and ((self.target.IsVisible and not self.target:IsVisible()) or (self.target.IsShown and not self.target:IsShown())) then
            self:Hide()
            return
        end
        self.t = (self.t or 0) + el
        if self.mode == "done" then
            self:SetBackdropBorderColor(0.25, 0.95, 0.30, 0.85)
            if self.bg then self.bg:SetColorTexture(0.20, 0.85, 0.25, 0.10) end
        elseif self.mode == "pulse" then
            local p = 0.5 + 0.5 * math.sin(self.t * 4.5)
            self:SetBackdropBorderColor(1, 0.82 + 0.14 * p, 0.10 + 0.25 * p, 0.65 + 0.35 * p)
            if self.bg then self.bg:SetColorTexture(1, 0.82, 0.08, 0.08 + 0.16 * p) end
        else
            self:SetBackdropBorderColor(1, 0.84, 0.1, 0.95)
            if self.bg then self.bg:SetColorTexture(1, 0.82, 0, 0.10) end
        end
    end)
    f:Hide()
    focusFrame = f
    return f
end

local function HideFocus()
    if focusFrame then
        focusFrame.target = nil
        focusFrame:Hide()
    end
end

local function ShowFocus(target, mode)
    if not target then HideFocus() return end
    local f = EnsureFocus()
    local pad = 4
    f.mode = mode or "steady"
    f.target = target
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", target, "TOPLEFT", -pad, pad)
    f:SetPoint("BOTTOMRIGHT", target, "BOTTOMRIGHT", pad, -pad)
    f:Show()
end

-- Sample target frame shown when clicking a name in the "Enemies nearby" tour step.
local POWER_COLOR = {
    WARRIOR = { 0.85, 0.18, 0.18 },
    ROGUE   = { 0.98, 0.86, 0.15 },
    DRUID   = { 0.20, 0.55, 0.98 },
}
local function EnsureFakeTarget()
    if fakeTarget then return fakeTarget end
    local f = CreateFrame("Frame", "WarpathTourTarget", UIParent, "BackdropTemplate")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetSize(244, 78)
    Backdrop(f, 0.95)
    f:SetBackdropBorderColor(0.85, 0.24, 0.18, 0.95)
    f.portrait = f:CreateTexture(nil, "ARTWORK")
    f.portrait:SetSize(42, 42)
    f.portrait:SetPoint("TOPLEFT", 10, -18)
    f.badge = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.badge:SetPoint("TOPLEFT", 58, -8)
    f.badge:SetTextColor(unpack(RED))
    f.badge:SetText("SAMPLE TARGET")
    f.close = CreateFrame("Button", nil, f)
    f.close:SetSize(14, 14)
    f.close:SetPoint("TOPRIGHT", -6, -6)
    f.close.tx = f.close:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    f.close.tx:SetPoint("CENTER")
    f.close.tx:SetText("×")
    f.close.tx:SetTextColor(0.85, 0.72, 0.35)
    f.close:SetScript("OnClick", function() f:Hide() end)
    f.name = f:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    f.name:SetPoint("TOPLEFT", 58, -22)
    f.name:SetWidth(174)
    f.name:SetJustifyH("LEFT")
    f.name:SetWordWrap(false)
    f.meta = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.meta:SetPoint("TOPLEFT", 58, -38)
    f.meta:SetTextColor(unpack(GREY))
    f.hpBg = f:CreateTexture(nil, "BACKGROUND")
    f.hpBg:SetColorTexture(0.12, 0.06, 0.06, 0.9)
    f.hpBg:SetPoint("TOPLEFT", 58, -53)
    f.hpBg:SetSize(174, 10)
    f.hp = f:CreateTexture(nil, "ARTWORK")
    f.hp:SetColorTexture(0.18, 0.72, 0.22, 0.95)
    f.hp:SetPoint("TOPLEFT", f.hpBg, "TOPLEFT", 1, -1)
    f.hp:SetSize(172, 8)
    f.pwBg = f:CreateTexture(nil, "BACKGROUND")
    f.pwBg:SetColorTexture(0.08, 0.08, 0.12, 0.9)
    f.pwBg:SetPoint("TOPLEFT", 58, -65)
    f.pwBg:SetSize(174, 6)
    f.pw = f:CreateTexture(nil, "ARTWORK")
    f.pw:SetPoint("TOPLEFT", f.pwBg, "TOPLEFT", 1, -1)
    f.pw:SetSize(140, 4)
    f:Hide()
    fakeTarget = f
    return f
end

function T.ShowFakeTarget(full, info)
    if not run or run.paused then return end
    local f = EnsureFakeTarget()
    info = info or {}
    local cls = info.class or "WARRIOR"
    local r, g, b = 1, 0.82, 0
    if ns.ClassColor then r, g, b = ns.ClassColor(cls) end
    f.name:SetText(ns.DisplayName and ns.DisplayName(full) or full)
    f.name:SetTextColor(r, g, b)
    local clsName = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[cls]) or (cls:sub(1, 1) .. cls:sub(2):lower())
    f.meta:SetText(("Level %s %s  \194\183  |cffff4030Hostile|r"):format(tostring(info.lv or "?"), clsName))
    local tc = CLASS_ICON_TCOORDS and CLASS_ICON_TCOORDS[cls]
    if tc then
        f.portrait:SetTexture("Interface\\GLUES\\CHARACTERCREATE\\UI-CHARACTERCREATE-CLASSES")
        f.portrait:SetTexCoord(tc[1], tc[2], tc[3], tc[4])
    else
        f.portrait:SetTexture(ns.C and ns.C.TEX_SKULL or "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8")
        f.portrait:SetTexCoord(0, 1, 0, 1)
    end
    local pc = POWER_COLOR[cls] or { 0.20, 0.55, 0.98 }
    f.pw:SetColorTexture(pc[1], pc[2], pc[3], 0.95)
    f:ClearAllPoints()
    if card and card:IsShown() then
        f:SetPoint("TOPLEFT", card, "BOTTOMLEFT", 0, -8)
    else
        f:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
    end
    f:Show()
    if T.OnInteract then T.OnInteract("nearby") end
end

-- A box's rect where it ends up: a box still sliding in (HudBoxes.lua) is
-- measured at its resting anchor, never its clamped mid-slide screen edge.
local function ScreenRect(f)
    if not f then return nil end
    if ns.Boxes and ns.Boxes.BaseRect then return ns.Boxes.BaseRect(f) end
    local l, t, rr, b = f:GetLeft(), f:GetTop(), f:GetRight(), f:GetBottom()
    if l and t and rr and b then return { l, t, rr, b } end
end

-- Every HUD box up now, but `skip` (the tour's own card and tag go in as
-- they're placed).
T.BOXES = { "WarpathHUD", "WarpathMugCounter", "WarpathAllyAsk", "WarpathSightings",
    "WarpathRollsHUD", "WarpathMugOffer", "WarpathMugArrive", "WarpathTourTag" }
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
    local w, h = (f:GetWidth() or 0) * k, (f:GetHeight() or 0) * k
    f.placed = { x, top, x + w, top - h }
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

-- The control the layout step wants next (the beacon and the card's arrow).
local function LayoutTarget()
    local cur = NextLayoutTask()
    local rolls = _G.WarpathRollsHUD
    local hasRolls = rolls and rolls:IsShown()
    if cur == "move" or cur == "rescale" then
        return hasRolls and rolls or S.hud, cur
    elseif cur == "resize" then
        return (hasRolls and rolls.resizeGrip) or (S.hud and S.hud.resizeGrip) or S.hud, cur
    elseif cur == "collapse" or cur == "uncollapse" then
        return (S.hud and S.hud.collapseBtn) or S.hud, cur
    end
    return S.hud, cur
end

-- Turn the card's arrow toward a rect: up or down along the facing edge
-- (as close to the target as the card allows), else left or right.
local function AimAt(f, r)
    local cr = (f and f.placed) or (f and ScreenRect(f))
    if not (cr and r) then return end
    local k = (ns.Boxes and ns.Boxes.K(f)) or 1
    local w = f:GetWidth() or T.W
    local tcx = (r[1] + r[3]) / 2
    local function X() return math.max(18, math.min(w - 18, (tcx - cr[1]) / k)) end
    if r[4] >= cr[2] - 1 then Point(f, "up", X())
    elseif r[2] <= cr[4] + 1 then Point(f, "down", X())
    elseif tcx < cr[1] then Point(f, "left")
    else Point(f, "right") end
end

UpdateFocus = function(i)
    if not (run and not run.paused and i and i > 0) then HideFocus() return end
    local st = T.STEPS[i]
    if not st then HideFocus() return end
    local mode = st.req and (T.CanAdvance() and "done" or "pulse") or "steady"
    if st.req == "layout" then
        local target = LayoutTarget()
        if target and target:IsShown() then
            ShowFocus(target, mode)
        else
            HideFocus()
        end
        return
    end
    local target = st.focusTarget and st.focusTarget() or st.box()
    if st.focus and target and target:IsShown() then
        ShowFocus(target, mode)
    else
        HideFocus()
    end
end

local function PlaceCard(i)
    local st = T.STEPS[i]
    local box = st.box()
    card.placed = nil
    tag:Hide()
    UpdateFocus(i)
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
    if st.fromAbove and box then
        local pr = ScreenRect(box)
        local hr = S.hud and ScreenRect(S.hud)
        if pr then
            local w, h = card:GetWidth(), card:GetHeight()
            local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 768
            local k = (ns.Boxes and ns.Boxes.K(card)) or 1
            local pipCx = (pr[1] + pr[3]) / 2
            local x = math.max(4, math.min(sw - w - 4, pipCx - w / 2))
            local anchorTop = math.max(pr[2], hr and hr[2] or pr[2])
            local top = anchorTop + T.GAP + h
            if top <= sh - 4 then
                Put(card, x, top)
                Point(card, "down", math.max(18, math.min(w - 18, (pipCx - x) / k)))
                return
            end
            -- no room above: drop directly below the table if clear, else beside
            if hr then
                local belowTop = hr[4] - T.GAP
                if belowTop - h >= 4 and not Hits(x, belowTop, w, h, Taken(card)) then
                    Put(card, x, belowTop)
                    Point(card, "up", math.max(18, math.min(w - 18, (pipCx - x) / k)))
                    return
                end
            end
        end
    end
    if st.avoidRolls then
        -- Stay completely clear of Who Rolled What (both before and after it opens)
        local hr = S.hud and ScreenRect(S.hud) or nil
        local rolls = _G.WarpathRollsHUD
        local rr = (rolls and rolls:IsShown()) and ScreenRect(rolls) or nil
        if hr then
            local w, h = card:GetWidth(), card:GetHeight()
            local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 768
            local k = (ns.Boxes and ns.Boxes.K(card)) or 1
            local rects = Taken(card)
            if not rr then
                local hk = (ns.Boxes and ns.Boxes.K and ns.Boxes.K(S.hud)) or 1
                rects[#rects + 1] = { hr[3] + 3, hr[2], hr[3] + 3 + 220 * hk, hr[2] - 148 * hk }
            end
            local function TryAbove(anchorTop)
                local ax = math.max(4, math.min(sw - w - 4, hr[1]))
                local aboveTop = anchorTop + T.GAP + h + 1
                if aboveTop <= sh - 4 and not Hits(ax, aboveTop, w, h, rects) then
                    Put(card, ax, aboveTop)
                    Point(card, "down", math.max(18, math.min(w - 18, ((hr[1] + hr[3]) / 2 - ax) / k)))
                    return true
                end
                return false
            end
            if st.preferAbove then
                if TryAbove(hr[2]) then return end
                if rr and rr[2] > hr[2] and TryAbove(rr[2]) then return end
            end
            -- 0. Collapse / expand next: straight under the War Table (and
            -- under Who Rolled What beside it) when there's no room above
            if st.req == "layout" and not T.CanAdvance() then
                local _, cur = LayoutTarget()
                if cur == "collapse" or cur == "uncollapse" then
                    local bottom = rr and math.min(hr[4], rr[4]) or hr[4]
                    local cx = math.max(4, math.min(sw - w - 4, hr[1]))
                    local ct = bottom - T.GAP - 1
                    if ct - h >= 4 and not Hits(cx, ct, w, h, rects) then
                        Put(card, cx, ct)
                        return
                    end
                end
            end
            local ref = rr or hr
            local rx = math.max(4, math.min(sw - w - 4, ref[1]))
            -- 1. Below Who Rolled What (if open) or below War Table
            local belowTop = ref[4] - T.GAP - 1
            if belowTop - h >= 4 and not Hits(rx, belowTop, w, h, rects) then
                Put(card, rx, belowTop)
                Point(card, "up", math.max(18, math.min(w - 18, ((ref[1] + ref[3]) / 2 - rx) / k)))
                return
            end
            -- 2. Below War Table if we tried Who Rolled What first
            if rr then
                local hx = math.max(4, math.min(sw - w - 4, hr[1]))
                local hb = hr[4] - T.GAP - 1
                if hb - h >= 4 and not Hits(hx, hb, w, h, rects) then
                    Put(card, hx, hb)
                    Point(card, "up", math.max(18, math.min(w - 18, ((hr[1] + hr[3]) / 2 - hx) / k)))
                    return
                end
            end
            -- 3. Above War Table / Who Rolled What
            local topAnchor = rr and math.max(hr[2], rr[2]) or hr[2]
            if TryAbove(topAnchor) then return end
            -- 4. Right of Who Rolled What (or reserved Rolls zone)
            local rightEdge = rr and rr[3] or (rects[#rects] and rects[#rects][3]) or hr[3]
            local rx2 = rightEdge + T.GAP + 1
            local ry2 = (hr[2] + hr[4]) / 2 + h / 2
            if rx2 + w <= sw - 4 and not Hits(rx2, ry2, w, h, rects) then
                Put(card, rx2, ry2)
                Point(card, "left")
                return
            end
            -- 5. Left of War Table
            local lx = hr[1] - T.GAP - w - 1
            if lx >= 4 and not Hits(lx, ry2, w, h, rects) then
                Put(card, lx, ry2)
                Point(card, "right")
                return
            end
        end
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
    if st.below then
        -- Keep the right-hand MUG animation stage clear: place below the mug
        -- card (or below where it lands under the War Table), falling back to
        -- above the War Table or left of the card.
        local br = (box and box:IsShown()) and ScreenRect(box) or nil
        local hr = S.hud and ScreenRect(S.hud) or nil
        local ref = br
        if not ref and hr then
            local hk = (ns.Boxes and ns.Boxes.K and ns.Boxes.K(S.hud)) or 1
            local estH = 88 * hk
            ref = { hr[1], hr[4] - 3, hr[3], hr[4] - 3 - estH }
        end
        if ref then
            local w, h = card:GetWidth(), card:GetHeight()
            local sw, sh = UIParent:GetWidth() or 1920, UIParent:GetHeight() or 768
            local k = (ns.Boxes and ns.Boxes.K(card)) or 1
            local cx = (ref[1] + ref[3]) / 2
            local x = math.max(4, math.min(sw - w - 4, ref[1]))
            local belowTop = ref[4] - T.GAP - 1
            local rects = Taken(card)
            if belowTop - h >= 4 and not Hits(x, belowTop, w, h, rects) then
                Put(card, x, belowTop)
                Point(card, "up", math.max(18, math.min(w - 18, (cx - x) / k)))
                return
            end
            local aboveRef = hr or ref
            local aboveTop = aboveRef[2] + T.GAP + h + 1
            if aboveTop <= sh - 4 and not Hits(x, aboveTop, w, h, rects) then
                Put(card, x, aboveTop)
                Point(card, "down", math.max(18, math.min(w - 18, ((aboveRef[1] + aboveRef[3]) / 2 - x) / k)))
                return
            end
            local lx = ref[1] - T.GAP - w - 1
            local ly = (ref[2] + ref[4]) / 2 + h / 2
            if lx >= 4 and not Hits(lx, ly, w, h, rects) then
                Put(card, lx, ly)
                Point(card, "right")
                return
            end
            Beside(card, box or S.hud)
            return
        end
    end
    Beside(card, box)
end

-- Place the card; on the layout step its arrow follows the next control.
local function Place(i)
    PlaceCard(i)
    local st = T.STEPS[i]
    if st and st.req == "layout" and not T.CanAdvance() then
        local target = LayoutTarget()
        if target and target:IsShown() then AimAt(card, ScreenRect(target)) end
    end
end

---------------------------------------------------------------------------
-- Samples: put up the step's, put away the last one's
---------------------------------------------------------------------------
local function Refresh()
    if ns.AllyAskRefresh then ns.AllyAskRefresh() end
    if ns.SightRefresh then ns.SightRefresh() end
    if ns.Gesture and ns.Gesture.CounterRefresh then ns.Gesture.CounterRefresh() end
end

local function PutAway(keepRolls)
    local G = ns.Gesture
    for _, n in ipairs({ "WarpathMugOffer", "WarpathMugArrive" }) do
        local f = _G[n]
        if f and f.sample then
            f:SetScript("OnUpdate", nil)
            f.phase, f.sample, f.answered, f.outDur = nil, nil, nil, nil
            if n == "WarpathMugArrive" then f.state = "idle" end
            if f.float then f.float:Hide() end
            f:Hide()
            f:SetAlpha(1)
        end
    end
    for _, n in ipairs({ "WarpathMugFly", "WarpathMugBack", "WarpathMugSend", "WarpathMugRound" }) do
        local fly = _G[n]
        if fly and fly:IsShown() then fly:Hide() end
    end
    do
        local f = _G.WarpathAllyAsk
        if f then
            if f.sampleDone then
                f.sampleDone = nil
                f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
                if f.accept then f.accept:Enable() end
                if f.decline then f.decline:Enable() end
            end
            if f.p and f.p.sample then
                if ns.Boxes then ns.Boxes.Unslide(f, false) else f:Hide() end
            end
        end
    end
    local seen = _G.WarpathSightings
    if seen and seen.sample then
        if ns.Boxes then ns.Boxes.Unslide(seen, false) else seen:Hide() end
    end
    if fakeTarget then fakeTarget:Hide() end
    HideFocus()
    if G then G.hidePip = nil end
    if run and run.big then ns.Overlay.Hide() run.big = nil end
    if run and run.lit and S.hud then run.lit = nil end
    if not keepRolls and run and run.openedRolls then
        run.openedRolls = nil
        if ns.HudRolls and ns.HudRolls.TourSet then
            ns.HudRolls.TourSet(false)
        elseif ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown() and ns.HudRolls.Toggle then
            ns.HudRolls.Toggle()
        end
    elseif not keepRolls and ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown() and ns.HudRolls.Render then
        ns.HudRolls.Render()
    end
    if S.hud and S.hud.tourChrome then S.hud.tourChrome = nil end
end

local function PutUp(i)
    local st = T.STEPS[i]
    local G = ns.Gesture
    Refresh()   -- the sample boxes (ally, nearby, mugs) come from T.Sample
    if st.sample == "mugoffer" and G then
        G.Offer({ name = "Thokk", class = "WARRIOR" }, "Thokk just hit level 40", 1, "level", "40", true)
    elseif st.sample == "mugarrive" and G then
        G.Arrive({ name = "Thokk", class = "WARRIOR" }, "for your first dungeon", false, 1, "first", "dungeon", true)
    elseif st.sample == "big" then
        local f = ns.faction or {}
        ns.Overlay.Show({ title = "DOUBLE KILL", sub = "Wreckless" .. DOT .. "2 without dying", r = f.r, g = f.g, b = f.b, hold = 3600 })
        run.big = true
    end
    if st.openRolls and ns.HudRolls then
        if not (ns.HudRolls.IsShown and ns.HudRolls.IsShown()) then
            run.openedRolls = true
            if ns.HudRolls.TourSet then ns.HudRolls.TourSet(true)
            elseif ns.HudRolls.Toggle then ns.HudRolls.Toggle() end
        elseif ns.HudRolls.Render then
            ns.HudRolls.Render()
        end
    elseif st.sampleRolls and ns.HudRolls and ns.HudRolls.IsShown and ns.HudRolls.IsShown() and ns.HudRolls.Render then
        ns.HudRolls.Render()
    end
    if st.moveCue and S.hud then
        S.hud:SetBackdropBorderColor(1, 0.92, 0.45, 1)   -- the hover's move cue (HudBoxes.lua)
        run.lit = true
    end
    if st.chrome and S.hud then
        S.hud.tourChrome = true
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
    local nextSt = i > 0 and T.STEPS[i] or nil
    local keepRolls = nextSt and (nextSt.sampleRolls or nextSt.openRolls) and true or false
    run.step = i
    PutAway(keepRolls)
    if i > 0 and nextSt and nextSt.req ~= "layout" and ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("world") then
        ns.Boxes.SetCollapsed("world", false)
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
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
    -- Re-place once after layout flush (and after slide-in) so real-client
    -- rects always match where the sample box ends up.
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function() if run and run.step == i and not run.paused then Place(i) end end)
        C_Timer.After(0.35, function() if run and run.step == i and not run.paused then Place(i) end end)
    end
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

function T.Next(force)
    if not run then return false end
    if run.step == 0 then FlyIn() return true end
    if not force and not T.CanAdvance() then return false end
    if run.step >= T.N then T.Finish("done") return true end
    Show(run.step + 1)
    return true
end

function T.Prev()
    if not run or not run.step or run.step <= 1 then return false end
    Show(run.step - 1)
    return true
end

-- The tour's end: done, skipped, or put away for good. Seen = never again
-- by itself (only /warpath tour).
function T.Finish(how)
    if not run then return end
    local was = run
    if was.wait then was.wait:Cancel() was.wait = nil end
    PutAway(false)
    run = nil
    if card then card:SetScript("OnUpdate", nil) card:Hide() card:SetScale(1) end
    if tag then tag:Hide() end
    if S.hud and was.hudWas == false then S.hud:Hide() end
    if was.lockedWas and cfg then cfg.hudLocked = true end
    if was.collapsedWas and ns.Boxes and ns.Boxes.SetCollapsed then
        ns.Boxes.SetCollapsed("world", true)
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
    if gdb then gdb.tour = { seen = ns.VERSION, at = time(), how = how } end
    Refresh()
    if ns.Boxes then ns.Boxes.Relayout() end
end

-- A fight, a dungeon or a death: put away, and back at the same step after.
function T.Pause()
    if not run or run.paused then return end
    if run.wait then run.wait:Cancel() run.wait = nil end
    PutAway(false)
    run.paused = true
    if run.lockedWas and cfg then cfg.hudLocked = true end
    if run.collapsedWas and ns.Boxes and ns.Boxes.SetCollapsed then
        ns.Boxes.SetCollapsed("world", true)
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
    if card then card:SetScript("OnUpdate", nil) card:Hide() end
    if tag then tag:Hide() end
    Refresh()
end

function T.Resume()
    if not run or not run.paused or Busy() then return end
    run.paused = nil
    if run.lockedWas and cfg then cfg.hudLocked = false end
    if ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("world") then
        ns.Boxes.SetCollapsed("world", false)
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
    if S.hud and not S.hud:IsShown() then S.hud:Show() end
    Show(run.step)
end

function T.OnInteract(key, extra)
    if not run or run.paused or not run.step or run.step <= 0 then return end
    local st = T.STEPS[run.step]
    if not st or st.req ~= key then return end
    if key == "lootrolls" and extra == true then run.openedRolls = true end
    run.done = run.done or {}
    if not run.done[run.step] then
        run.done[run.step] = true
        RefreshStatus()
    end
    if key == "lootrolls" then Place(run.step) end
end

function T.OnRollsShown()
    if not run or run.paused or not run.step or run.step <= 0 then return end
    local st = T.STEPS[run.step]
    if st and st.avoidRolls then Place(run.step) end
end

function T.OnLayoutAction(what)
    if not run or run.paused or not run.step or run.step <= 0 then return end
    local st = T.STEPS[run.step]
    if not st or st.req ~= "layout" then return end
    run.layoutDone = run.layoutDone or {}
    if what == "uncollapse" and not run.layoutDone.collapse then return end
    run.layoutDone[what] = true
    local all = true
    for _, k in ipairs(LAYOUT_KEYS) do
        if not run.layoutDone[k] then all = false break end
    end
    if all then
        run.done = run.done or {}
        run.done[run.step] = true
    end
    RefreshStatus()
    Place(run.step)
    -- once the client has laid out the resized table (a collapse moves the + button)
    local i = run.step
    if C_Timer and C_Timer.After then
        C_Timer.After(0.05, function() if run and run.step == i and not run.paused then RefreshStatus() Place(i) end end)
    end
end

function T.TooltipHint(where)
    if not run or run.paused or not run.step or run.step <= 0 then return end
    local st = T.STEPS[run.step]
    if not (st and st.req) or T.CanAdvance() then return end
    if where == "hud" and st.req == "hudclick" then
        local hc = run.hudClick or {}
        if not hc.left and not hc.right then
            GameTooltip:AddLine("Tour: Left-click and right-click this table", 1, 0.82, 0)
        elseif not hc.left then
            GameTooltip:AddLine("Tour: Now left-click this table", 1, 0.82, 0)
        elseif not hc.right then
            GameTooltip:AddLine("Tour: Now right-click this table", 1, 0.82, 0)
        end
    elseif where == "hud" and st.req == "layout" then
        local cur = NextLayoutTask()
        local msg = cur == "move" and "Tour: Drag this table or Who Rolled What"
            or cur == "resize" and "Tour: Drag the bottom-right corner grip to resize"
            or cur == "rescale" and "Tour: Hold Ctrl + mouse wheel to rescale"
            or cur == "collapse" and "Tour: Click '-' at the top-right to collapse"
            or cur == "uncollapse" and "Tour: Click '+' at the top-right to expand"
        if msg then GameTooltip:AddLine(msg, 1, 0.82, 0) end
    end
end

function T.OnHudClick(button)
    if not run or run.paused or not run.step or run.step <= 0 then return end
    local st = T.STEPS[run.step]
    if not st or st.req ~= "hudclick" then return end
    run.hudClick = run.hudClick or {}
    if button == "LeftButton" then run.hudClick.left = true
    elseif button == "RightButton" then run.hudClick.right = true
    else return end
    if run.hudClick.left and run.hudClick.right then
        run.done = run.done or {}
        run.done[run.step] = true
    end
    RefreshStatus()
end

function T.OnSampleAction(kind, action)
    if not run or run.paused then return end
    local st = T.STEPS[run.step]
    if not st or st.sample ~= kind then return end
    run.done = run.done or {}
    run.done[run.step] = true
    if card and card.replay then
        card.replay:Show()
    end
    RefreshStatus()
end

-- manual: /warpath tour (it says why it waits)
function T.Start(manual)
    if run then T.Finish("restarted") end
    PickSteps()
    if ns.Screen then ns.Screen.Hide() end
    if not card then CreateCard() end
    local why = Busy()
    local collapsedWas = ns.Boxes and ns.Boxes.Collapsed and ns.Boxes.Collapsed("world") or false
    local lockedWas = cfg and cfg.hudLocked == true or false
    run = { step = 0, manual = manual, hudWas = S.hud and S.hud:IsShown(), collapsedWas = collapsedWas,
        lockedWas = lockedWas, done = {}, hudClick = {}, layoutDone = {} }
    if why then
        run.paused = true
        if manual then ns.Print("the war table tour starts as soon as " .. (why == "fight" and "this fight ends."
            or why == "instance" and "you're back outside." or why == "dead" and "you're back on your feet." or "the war table is up.")) end
        return
    end
    if lockedWas and cfg then cfg.hudLocked = false end
    if S.hud and not S.hud:IsShown() then S.hud:Show() end   -- a table switched off shows for the tour
    if collapsedWas and ns.Boxes and ns.Boxes.SetCollapsed then
        ns.Boxes.SetCollapsed("world", false)
        if ns.UpdateHUD then ns.UpdateHUD() end
    end
    Show(0)
end

-- Once per account: never seen (a new install, or the 3.10.2 update).
-- AUTO: the test harness turns the by-itself start off (harness.py); the
-- Tour tests turn it back on.
T.AUTO = true
function T.Due() return T.AUTO and type(gdb) == "table" and gdb.tour == nil end

function T.Maybe()
    if run then T.Resume() return end
    if ns.Screen and ns.Screen.Due() then   -- a new install is asked first; its answer calls this again
        if S.ready and not Busy() then ns.Screen.Show() end
        return
    end
    if not T.Due() or not S.ready or Busy() then return end
    T.Start(false)
end

do
    local ev = CreateFrame("Frame")
    for _, e in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "ZONE_CHANGED_NEW_AREA",
        "PLAYER_DEAD", "PLAYER_UNGHOST", "PLAYER_ALIVE" }) do ev:RegisterEvent(e) end
    ev:SetScript("OnEvent", function(_, e)
        if not gdb then return end
        if e == "PLAYER_REGEN_DISABLED" or e == "PLAYER_DEAD" then
            if ns.Screen then ns.Screen.Hide() end
            T.Pause()
            return
        end
        -- after a fight, a load or a zone: give the client a moment (the instance flag, the table)
        C_Timer.After(e == "PLAYER_ENTERING_WORLD" and 12 or 2, function()
            if ns.Screen and ns.Screen.Shown() and Busy() then ns.Screen.Hide() end
            if run and Busy() then T.Pause() return end
            T.Maybe()
        end)
    end)
    T.events = ev
end
