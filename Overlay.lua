-- Warpath: Overlay
-- Big text for your own multi-kills and streaks (and dangerous-ground
-- warnings): a raid-warning look in Warpath's own frame, in its own lane
-- just below the kill caption. One frame, upgraded in place: a new kill
-- while it shows changes the title, punches again and restarts the timer.
-- Clicks pass through it.
local ADDON, ns = ...
local C, S = ns.C, ns.S

local cfg
ns.OnBind(function() cfg = ns.cfg end)

local Overlay = {}
local frame, inner, sound
local SIZES = { small = { 22, 12 }, medium = { 28, 14 }, large = { 36, 17 } }
local PUNCH, HOLD, FADE, ALPHA = 0.15, 1.2, 0.4, 0.9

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
    frame:Hide()
    frame:SetScript("OnUpdate", function(self, elapsed)
        self.t = self.t + elapsed
        local t = self.t
        if t < PUNCH then
            inner:SetScale(1 + (self.punch - 1) * (1 - t / PUNCH))
        else
            inner:SetScale(1)
        end
        local a, hold = ALPHA, self.hold
        if t > PUNCH + hold then a = ALPHA * math.max(0, 1 - (t - PUNCH - hold) / FADE) end
        self:SetAlpha(a)
        if t >= PUNCH + hold + FADE then self:Hide() end
    end)
end

-- Where the lane is: just below the kill caption's bottom edge.
local function LaneY()
    local bottom = ns.CaptionBottom and ns.CaptionBottom()
    if bottom then return bottom - 8 end
    local top = ns.CardTop and ns.CardTop() or -math.floor(UIParent:GetHeight() * 0.165)
    return top - 68
end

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
    Paint(band, BAND_RGB[1], BAND_RGB[2], BAND_RGB[3], BAND_A)
    local c = o.grudge and RUBRIC or ns.faction or RUBRIC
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
    return frame and frame:IsShown() and frame.t < PUNCH + frame.hold
end

-- How long text meant to be read stays up: about a second per 10 letters of
-- the subline, at least 7 s and at most 12 s (3.8.6; 4 to 6.5 s until 3.8.5
-- was too short, Joe). Kill text keeps the short flash (HOLD).
function Overlay.ReadHold(text)
    return math.min(12, math.max(7, 2 + #(text or "") / 10))
end

-- o = { title, sub (or victim = { name, class, lv } + note), grudge (rubric
--       hairlines), r, g, b, small (streak ended, ground), sound key,
--       hold (seconds at full strength; default HOLD, the kill flash) }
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
    frame:ClearAllPoints()
    frame:SetPoint("TOP", UIParent, "TOP", 0, LaneY())
    frame.t, frame.punch, frame.hold = 0, o.small and 1.1 or 1.25, o.hold or HOLD
    inner:SetScale(frame.punch)
    frame:SetAlpha(ALPHA)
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

ns.Overlay = Overlay
