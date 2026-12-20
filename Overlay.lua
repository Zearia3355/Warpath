-- Warpath: Overlay
-- Big text for your own multi-kills and streaks (and dangerous-ground
-- warnings): a raid-warning look in Warpath's own frame, in its own lane
-- just below the kill caption. One frame, upgraded in place: a new kill
-- while it shows changes the title, punches again and restarts the timer.
-- Clicks pass through it.
--
-- 3.10.2 (Joe 00:51Z Dec 20, "one core style"; AD in the style guide): every
-- message in the middle of the screen is this band, the small size of
-- contested ground. Only the title colour, the words and one size step
-- (multi-kills and streak names) change. The game's raid-warning banner is
-- retired for honorable kills, avenged, grudge sighted and a grudge in your
-- group (Record.lua, Grudge.lua). The lane sits about 10% down the screen
-- (Joe 00:52Z, 01:22Z). Two tones (Joe 01:22Z; green picked 03:21Z):
--   hostile   red hairlines, true-red titles (Overlay.HOSTILE)
--   friendly  mugs and allies: a green band, green hairlines, a gold title
--             in sentence case, a cream subline, a 0.45 s spring in; mug
--             lines get a mug either side of the title and a clink
--             (Overlay.FRIENDLY)
-- Ground warnings keep their heat colours; streak ended stays grey.
-- Centre cues (Overlay.Cue, Joe 01:25Z): when a war-table box comes up, a
-- line here names who and what, "on your war table". They complement the
-- boxes, never replace them, wait at most CUE_WAIT for a message already up
-- (else they're skipped), and /warpath cues off turns them off.
local ADDON, ns = ...
local C, S = ns.C, ns.S

local cfg
ns.OnBind(function() cfg = ns.cfg end)

local Overlay = {}
local frame, inner, sound
local SIZES = { small = { 22, 12 }, medium = { 28, 14 }, large = { 36, 17 } }
local PUNCH, HOLD, FADE, ALPHA = 0.15, 1.2, 0.4, 0.9
local SPRING, CLINK = 0.45, 0.3      -- the friendly entrance, then the clink's sparkle
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\hud\\"
Overlay.LANE = 0.10                  -- the lane's top, as a share of the screen's height down
Overlay.CUE_WAIT, Overlay.CUE_HOLD = 2, 3
-- the two tones (A+; friendly green, Joe 03:21Z Dec 20)
Overlay.HOSTILE = { r = 1, g = 0.16, b = 0.10, line = { r = 1, g = 0.16, b = 0.10 } }
Overlay.FRIENDLY = { r = 1, g = 0.82, b = 0, line = { r = 0.35, g = 0.95, b = 0.45 }, band = { 0.06, 0.24, 0.09 },
    sr = 0.96, sg = 0.90, sb = 0.76, spring = true }

-- Escalating Blizzard sounds per tier (name in SOUNDKIT, numeric fallback).
local SOUNDS = {
    double = { "PVP_THROUGH_QUEUE", 8459 }, triple = { "READY_CHECK", 8960 },
    quad = { "RAID_WARNING", 8959 }, bloodbath = { "LEVELUPSOUND", 888 },
    streak = { "READY_CHECK", 8960 }, legend = { "LEVELUPSOUND", 888 },
    danger = { "RAID_WARNING", 8959 }, contested = { "IG_QUEST_LOG_OPEN", 875 },
}

local function Build()
    frame = CreateFrame("Frame", "WarpathBigText", UIParent)
    frame:SetSize(800, 90)
    frame:SetFrameStrata("HIGH")
    frame:EnableMouse(false)
    if frame.SetMouseClickEnabled then frame:SetMouseClickEnabled(false) end
    inner = CreateFrame("Frame", nil, frame)
    inner:SetSize(800, 90)
    inner:SetPoint("CENTER")
    inner:EnableMouse(false)
    -- 3.10 concept C2 "struck banner": a dark band behind the words, soft at
    -- both ends (solid middle + two alpha gradients), with a 1 px hairline
    -- along its top and bottom in the faction's colour (rubric red for a
    -- settled grudge). Sized to the text in Show.
    local band = {}
    for i, key in ipairs({ "mid", "left", "right" }) do
        local t = inner:CreateTexture(nil, "BACKGROUND")
        t:SetColorTexture(1, 1, 1, 1)
        band[key] = t
    end
    band.left:SetPoint("RIGHT", band.mid, "LEFT")
    band.right:SetPoint("LEFT", band.mid, "RIGHT")
    band.lines = {}
    for i, edge in ipairs({ "TOP", "BOTTOM" }) do
        local l = {}
        for _, key in ipairs({ "mid", "left", "right" }) do
            local t = inner:CreateTexture(nil, "BORDER")
            t:SetColorTexture(1, 1, 1, 1)
            t:SetHeight(1)
            l[key] = t
        end
        l.mid:SetPoint(edge, band.mid, edge)
        l.left:SetPoint("RIGHT", l.mid, "LEFT")
        l.right:SetPoint("LEFT", l.mid, "RIGHT")
        band.lines[i] = l
    end
    inner.band = band
    inner.title = inner:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    inner.title:SetPoint("TOP", 0, 0)
    inner.sub = inner:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    inner.sub:SetPoint("TOP", inner.title, "BOTTOM", 0, -3)
    for _, fs in ipairs({ inner.title, inner.sub }) do
        fs:SetShadowOffset(1, -1)
        fs:SetShadowColor(0, 0, 0, 1)
    end
    -- a mug line's two mugs, either side of the title, tilted toward it,
    -- and the clink's sparkle over it (the war table's own art)
    inner.mugs = {}
    for i, side in ipairs({ -1, 1 }) do
        local m = inner:CreateTexture(nil, "ARTWORK")
        m:SetTexture(ART .. "mug")
        if side < 0 then m:SetTexCoord(1, 0, 0, 1) end   -- the left one faces in
        m.side = side
        m:Hide()
        inner.mugs[i] = m
    end
    inner.clink = inner:CreateTexture(nil, "OVERLAY")
    inner.clink:SetTexture(ART .. "clink")
    inner.clink:SetPoint("BOTTOM", inner.title, "TOP", 0, 2)
    inner.clink:Hide()
    frame:Hide()
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + elapsed
        local t, pin = self.t, self.pin
        if self.spring then
            -- 0.7 up past 1 (about 1.12) and back, in SPRING s
            local u = math.min(1, t / SPRING)
            inner:SetScale(u < 1 and (0.7 + 0.3 * u + 0.16 * math.sin(math.pi * math.min(1, u * 1.6)) * (1 - u)) or 1)
            -- the mugs swing in and clink at the end
            for _, m in ipairs(inner.mugs) do
                if m:IsShown() then
                    m:ClearAllPoints()
                    local gap = 8 + 30 * (1 - u) ^ 2
                    if m.side < 0 then m:SetPoint("RIGHT", inner.title, "LEFT", -gap, 0)
                    else m:SetPoint("LEFT", inner.title, "RIGHT", gap, 0) end
                    m:SetAlpha(math.min(1, u * 2))
                    if m.SetRotation then pcall(m.SetRotation, m, -m.side * (0.4 * (1 - u) + 0.09 * u)) end
                end
            end
            local c = inner.clink
            if self.mugs and t >= SPRING and t < SPRING + CLINK then
                local k = (t - SPRING) / CLINK
                c:SetSize(34 + 26 * k, 34 + 26 * k)
                c:SetAlpha(1 - math.abs(2 * k - 1))
                c:Show()
            else
                c:Hide()
            end
        elseif t < PUNCH then
            inner:SetScale(1 + (self.punch - 1) * (1 - t / PUNCH))
        else
            inner:SetScale(1)
        end
        local a, hold = ALPHA, self.hold
        if t > pin + hold then a = ALPHA * math.max(0, 1 - (t - pin - hold) / FADE) end
        if self.spring and t < pin then a = ALPHA * math.min(1, t / SPRING * 2.5) end
        self:SetAlpha(a)
        if t >= pin + hold + FADE then self:Hide() end
    end)
end

-- Where the lane is (3.10.2): about 10% down the screen. A kill caption
-- (the screenshot's, 16.5% down) is drawn for a moment only; if the band
-- would reach it, the lane drops just below it, as before, so the two never
-- overlap. h: the band's height.
local function LaneY(h)
    local y = -math.floor(UIParent:GetHeight() * Overlay.LANE)
    local bottom = ns.CaptionBottom and ns.CaptionBottom()
    if bottom then
        local top = ns.CardTop and ns.CardTop() or -math.floor(UIParent:GetHeight() * 0.165)
        if y - (h or 64) < top + 4 then return bottom - 8 end
    end
    return y
end
Overlay.LaneY = LaneY

-- The band: BAND_H tall, the text's width + BAND_PAD, the last BAND_END at
-- each end fading out. Colours: the band near-black brown, the hairlines
-- the player's faction colour, or rubric red for a grudge settled.
local BAND_H, BAND_PAD, BAND_END, BAND_A = 64, 160, 56, 0.72
local BAND_RGB = { 0.03, 0.02, 0.01 }
local RUBRIC = { r = 0.8, g = 0.2, b = 0.14 }

local function Paint(trio, r, g, b, a)
    trio.mid:SetColorTexture(r, g, b, a)
    trio.left:SetColorTexture(1, 1, 1, 1)
    trio.left:SetGradient("HORIZONTAL", CreateColor(r, g, b, 0), CreateColor(r, g, b, a))
    trio.right:SetColorTexture(1, 1, 1, 1)
    trio.right:SetGradient("HORIZONTAL", CreateColor(r, g, b, a), CreateColor(r, g, b, 0))
end

local function SizeBand(o)
    local band = inner.band
    local tw = math.max(inner.title:GetStringWidth() or 0, inner.sub:GetStringWidth() or 0)
    local th = (inner.title:GetStringHeight() or 0) + 3 + ((o.sub or o.victim) and (inner.sub:GetStringHeight() or 0) or 0)
    local w = math.floor(tw + BAND_PAD + 0.5)
    local mid = math.max(1, w - 2 * BAND_END)
    band.mid:ClearAllPoints()
    band.mid:SetPoint("CENTER", inner, "TOP", 0, -math.floor(th / 2 + 0.5))
    band.mid:SetSize(mid, BAND_H)
    band.left:SetSize(BAND_END, BAND_H)
    band.right:SetSize(BAND_END, BAND_H)
    local bc = o.band or BAND_RGB
    Paint(band, bc[1], bc[2], bc[3], BAND_A)
    local c = o.line or (o.grudge and RUBRIC) or ns.faction or RUBRIC
    for _, l in ipairs(band.lines) do
        l.mid:SetWidth(mid)
        l.left:SetWidth(BAND_END)
        l.right:SetWidth(BAND_END)
        Paint(l, c.r, c.g, c.b, 0.9)
    end
end

-- The subline for a kill: the victim's name in class colour, then grey
-- "Level 34 Mage" (and any grey note, "killed you 3 times").
local function VictimLine(v, note)
    local cc = RAID_CLASS_COLORS and RAID_CLASS_COLORS[v.class or ""]
    local hex = cc and ("%02x%02x%02x"):format(cc.r * 255, cc.g * 255, cc.b * 255) or "ffffff"
    local cls = (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[v.class or ""])
        or (v.class and v.class:sub(1, 1) .. v.class:sub(2):lower()) or ""
    local rest = ((v.lv and ("Level " .. v.lv .. " ") or "") .. cls)
    if note then rest = rest .. "  \194\183  " .. note end
    return ("|cff%s%s|r  |cffa1a1a1%s|r"):format(hex, v.name or "?", rest)
end

local function SetFont(fs, size)
    local path, _, flags = fs:GetFont()
    if path then pcall(fs.SetFont, fs, path, size, flags) end
end

function Overlay.Busy()
    return frame and frame:IsShown() and frame.t < frame.pin + frame.hold and true or false
end

-- How long text meant to be read stays up: about a second per 10 letters of
-- the subline, at least 7 s and at most 12 s (3.8.6; 4 to 6.5 s until 3.8.5
-- was too short, Joe). Kill text keeps the short flash (HOLD).
function Overlay.ReadHold(text)
    return math.min(12, math.max(7, 2 + #(text or "") / 10))
end

-- o = { title, sub (or victim = { name, class, lv } + note), grudge (rubric
--       hairlines), r, g, b, small (streak ended, ground), sound key,
--       hold (seconds at full strength; default HOLD, the kill flash),
--       line = { r, g, b } hairlines, band = { r, g, b }, sr, sg, sb (the
--       subline), spring (the friendly entrance), mugs (a mug either side) }
-- Overlay.Tone(o, Overlay.HOSTILE) fills in a tone's colours.
function Overlay.Tone(o, tone)
    for k, v in pairs(tone) do if o[k] == nil then o[k] = v end end
    return o
end

function Overlay.Show(o)
    if S.inInstance then return end
    if not frame then Build() end
    local size = SIZES[cfg.overlaySize] or SIZES.medium
    local k = o.small and 0.72 or 1
    SetFont(inner.title, math.floor(size[1] * k + 0.5))
    SetFont(inner.sub, size[2])
    inner.title:SetText(o.title or "")
    inner.title:SetTextColor(o.r or 1, o.g or 0.82, o.b or 0)
    inner.sub:SetText(o.victim and VictimLine(o.victim, o.note) or o.sub or "")
    inner.sub:SetTextColor(o.sr or 1, o.sg or 1, o.sb or 1)
    SizeBand(o)
    for _, m in ipairs(inner.mugs) do
        local sz = math.floor((inner.title:GetStringHeight() or 20) * 1.5 + 0.5)
        m:SetSize(sz, sz)
        m:SetShown(o.mugs and true or false)
        m:ClearAllPoints()
        if m.side < 0 then m:SetPoint("RIGHT", inner.title, "LEFT", -8, 0) else m:SetPoint("LEFT", inner.title, "RIGHT", 8, 0) end
        m:SetAlpha(1)
    end
    inner.clink:Hide()
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", 0, LaneY(BAND_H))
    frame.t, frame.punch, frame.hold = 0, o.small and 1.1 or 1.25, o.hold or HOLD
    frame.spring, frame.mugs = o.spring and true or false, o.mugs and true or false
    frame.pin = frame.spring and SPRING or PUNCH
    inner:SetScale(frame.spring and 0.7 or frame.punch)
    frame:SetAlpha(frame.spring and 0 or ALPHA)
    frame:Show()
    -- the previous tier's sound stops first
    if sound and StopSound then pcall(StopSound, sound) sound = nil end
    local snd = o.sound and SOUNDS[o.sound]
    if snd and cfg.sound then
        local id = (SOUNDKIT and SOUNDKIT[snd[1]]) or snd[2]
        local ok, will, handle = pcall(PlaySound, id, "Master")
        if ok and will then sound = handle end
    end
end

function Overlay.Hide() if frame then frame:Hide() end end

-- A message, or with "Announce on screen" off its chat line (as the
-- raid-warning banner did). chat: the line for chat (nil: nothing).
function Overlay.Say(o, chat)
    if S.inInstance then return end
    if not cfg.announce then
        if chat then ns.Print(chat) end
        return
    end
    Overlay.Show(o)
end

-- Centre cues: one waits at a time (the newest), at most CUE_WAIT s while a
-- message is up, then it's skipped. Off with /warpath cues off, with
-- "Announce on screen" off, and while the tour runs.
local waiting, waitSince, waitTicker
local function Flush()
    if not waiting then return end
    if not Overlay.Busy() then
        local o = waiting
        waiting = nil
        Overlay.Show(o)
    elseif GetTime() - waitSince >= Overlay.CUE_WAIT then
        waiting = nil
    end
    if not waiting and waitTicker then waitTicker:Cancel() waitTicker = nil end
end
Overlay.FlushCue = Flush

function Overlay.Cue(o)
    if not cfg or cfg.centreCues == false or not cfg.announce or S.inInstance then return end
    if ns.Tour and ns.Tour.Active and ns.Tour.Active() then return end
    o.small = true
    o.hold = o.hold or Overlay.CUE_HOLD
    if not Overlay.Busy() then
        waiting = nil
        Overlay.Show(o)
        return true
    end
    waiting, waitSince = o, GetTime()
    if not waitTicker and C_Timer and C_Timer.NewTicker then waitTicker = C_Timer.NewTicker(0.25, Flush) end
    return false
end

-- The cue for a box: " · on your war table" after its words.
-- 3.10.2 (Joe 05:46Z Dec 20, sublines read in a second): the cue no longer
-- adds "· on your war table"; the box sliding in beside it says where.
Overlay.TABLE = ""
Overlay.ANSWER = ""


ns.Overlay = Overlay
