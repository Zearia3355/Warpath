-- Warpath: HudRares (3.12.0)
-- A rare mob in a dungeon (Joe, 2026-12-30: "C+D", with the star in both):
--   a silver star over its nameplate until it dies, and
--   the dungeon overlay turns silver for SHOW s, its title the rare's name.
-- The game says which mobs are rare (UnitClassification), for what this client
-- can see: nameplates, your target and your mouse. In a dungeon the name may be
-- hidden from addons, and its type and GUID with it (never its level or rank):
-- it can still be drawn, never compared, joined or measured.
-- Right-click the dungeon overlay to turn it off (cfg.dgRares).
local ADDON, ns = ...

local HR = {}
ns.HudRares = HR

local STAR = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_1"   -- the game's own, drawn grey
local SILVER = { 0.80, 0.88, 1.00 }
local SHOW, PULSES, PULSE = 6, 3, 0.6    -- the overlay: seconds in all, and its opening pulses
local DROP, BOB = 0.3, 9                 -- the star: falls in, then bobs this many units, calmer after 4 s
local AGAIN = 120                        -- the same rare back within this isn't news
HR.SHOW, HR.AGAIN = SHOW, AGAIN

local marks = {}      -- nameplate unit -> its star (a frame on the plate)
local live = {}       -- nameplate unit -> the rare on it: { key, look }
local seen = {}       -- key or look -> when it was last in view
local named = {}      -- look -> how many of that look were named
local queue = {}      -- rares still to be named on the overlay
local now             -- the one it names: { name, hidden, at }
local driver = CreateFrame("Frame")

local function Secret(v) return ns.Secret and ns.Secret(v) end
local function Safe(fn, ...)
    if not fn then return nil end
    local ok, v = pcall(fn, ...)
    if ok and not Secret(v) then return v end
    return nil    -- said out loud: tostring(Safe(...)) fails on no value at all
end

local function InDungeon()
    if not IsInInstance then return false end
    local ok, inside, kind = pcall(IsInInstance)
    return ok and not Secret(inside) and not Secret(kind) and inside == true and kind == "party"
end

function HR.On()
    return not (ns.cfg and ns.cfg.dgRares == false)
end

-- The one dungeon rare the game doesn't mark as one: Ragglesnout, Razorfen Downs.
local function Unmarked(unit)
    local guid = Safe(UnitGUID, unit)
    return type(guid) == "string" and guid:find("%-7354%-%x+$") ~= nil
end

-- A living rare you could fight. What the game won't say counts as "could be",
-- except the one thing that matters: that it's rare.
local function IsRare(unit)
    local rank = Safe(UnitClassification, unit)
    if rank ~= "rare" and rank ~= "rareelite" and not Unmarked(unit) then return false end
    return Safe(UnitIsDead, unit) ~= true and Safe(UnitIsPlayer, unit) ~= true
        and Safe(UnitPlayerControlled, unit) ~= true and Safe(UnitIsFriend, "player", unit) ~= true
end

---------------------------------------------------------------------------
-- The star on the nameplate
---------------------------------------------------------------------------
local function MarkTick(self, elapsed)
    self.t = self.t + elapsed
    local t, y = self.t, 0
    if t < DROP then
        local u = t / DROP
        y = 46 * (1 - u * u)
        self:SetAlpha(math.min(1, t / 0.12))
    else
        y = BOB * math.abs(math.sin((t - DROP) * 2.4)) * (t < 4 and 1 or 0.6)
        self:SetAlpha(1)
    end
    self.star:SetPoint("TOP", 0, y)
end

local function Mark(unit)
    local ok, plate = pcall(C_NamePlate.GetNamePlateForUnit, unit)
    if not ok or not plate then return end
    local m = plate.WarpathRareMark
    if not m then
        m = CreateFrame("Frame", nil, plate)
        m:SetSize(60, 50)
        m:SetPoint("BOTTOM", plate, "TOP", 0, 2)
        m:EnableMouse(false)
        m.star = m:CreateTexture(nil, "ARTWORK")
        m.star:SetTexture(STAR)
        m.star:SetDesaturated(true)
        m.star:SetVertexColor(unpack(SILVER))
        m.star:SetSize(38, 38)
        m.star:SetPoint("TOP")
        m.word = m:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        m.word:SetPoint("BOTTOM")
        m.word:SetText("RARE")
        m.word:SetTextColor(unpack(SILVER))
        m.word:SetShadowOffset(1, -1)
        m.word:SetShadowColor(0, 0, 0, 1)
        m:SetScript("OnUpdate", MarkTick)
        plate.WarpathRareMark = m
    end
    m.t = 0
    m:SetAlpha(0)
    m:Show()
    marks[unit] = m
end

local function Unmark(unit)
    if marks[unit] then marks[unit]:Hide() end
    marks[unit], live[unit] = nil, nil
end

---------------------------------------------------------------------------
-- The overlay
---------------------------------------------------------------------------
-- How silver its edge is right now, 0 to 1.
function HR.Glow()
    if not now then return 0 end
    local t = GetTime() - now.at
    if t < PULSES * PULSE then return 0.5 - 0.5 * math.cos(t * 2 * math.pi / PULSE) end
    return math.max(0, math.min(1, (SHOW - t) / 0.4))
end

function HR.Showing() return now ~= nil end

-- Every edge colour of the dungeon overlay goes through here (HudInstance.lua),
-- so a refresh in the middle of a pulse doesn't flash gold.
function HR.Edge(f, color)
    f.rareEdge = color
    local k = HR.Glow()
    f:SetBackdropBorderColor(color[1] + (SILVER[1] - color[1]) * k, color[2] + (SILVER[2] - color[2]) * k,
        color[3] + (SILVER[3] - color[3]) * k, color[4] or 1)
end

-- The title: the star and the rare's name over the dungeon's, which stays put
-- underneath, so nothing reads a hidden name. The mug counter beside it makes
-- room. room: what a title may take up without the counter. True while it shows.
function HR.Title(f, room, pip)
    if not now then
        if f.rareText and f.rareOn then
            f.rareOn = nil
            f.rareText:Hide()
            f.rareHidden:Hide()
            f.rareStar:Hide()
            f.title:SetAlpha(1)
            if pip then pip:SetAlpha(1) end
        end
        return false
    end
    if not f.rareText then
        f.rareStar = f:CreateTexture(nil, "ARTWORK")
        f.rareStar:SetTexture(STAR)
        f.rareStar:SetDesaturated(true)
        f.rareStar:SetVertexColor(unpack(SILVER))
        f.rareStar:SetSize(14, 14)
        f.rareStar:SetPoint("LEFT", f.title, "LEFT", 0, 0)
        -- one for names that can be read, one for hidden ones: a font string that
        -- has held a hidden name can't be measured again, whatever it holds later
        for _, k in ipairs({ "rareText", "rareHidden" }) do
            local t = f:CreateFontString(nil, "ARTWORK", k == "rareText" and "GameFontNormal" or "GameFontNormalSmall")
            t:SetPoint("LEFT", f.title, "LEFT", 18, 0)
            t:SetJustifyH("LEFT")
            t:SetWordWrap(false)
            f[k] = t
        end
    end
    local w = room - 18
    local fs = now.hidden and f.rareHidden or f.rareText
    f[now.hidden and "rareText" or "rareHidden"]:Hide()
    if now.hidden then
        -- can't be measured: the small size, which the longest rare's name fits
        fs:SetText(now.name)
    else
        fs:SetWidth(0)
        fs:SetFontObject(GameFontNormal)
        local name = now.name or "Rare nearby"
        fs:SetText(now.name and "Rare: " .. name or name)
        if (fs:GetStringWidth() or 0) > w then fs:SetText(name) end
        if (fs:GetStringWidth() or 0) > w then fs:SetFontObject(GameFontNormalSmall) end
    end
    fs:SetTextColor(unpack(SILVER))
    fs:SetWidth(w)
    fs:Show()
    f.rareStar:Show()
    f.rareOn = true
    f.title:SetAlpha(0)
    if pip then pip:SetAlpha(0) end
    return true
end

local function Refresh()
    if ns.HudInstance and ns.HudInstance.Refresh then pcall(ns.HudInstance.Refresh) end
end

local function Paint()
    local f = WarpathDungeonHUD
    if f and f.rareEdge and f:IsShown() then HR.Edge(f, f.rareEdge) end
end

-- Name one rare, then the next in line. The colour moves every frame; the
-- timer ends it.
local function Next()
    now = table.remove(queue, 1)
    driver:SetScript("OnUpdate", now and Paint or nil)
    if now then
        local mine = now
        now.at = GetTime()
        C_Timer.After(SHOW, function() if now == mine then Next() end end)
    end
    Refresh()
end

local function Announce(name, hidden)
    queue[#queue + 1] = { name = name, hidden = hidden }
    if not now then Next() end
end

---------------------------------------------------------------------------
-- What's in view
---------------------------------------------------------------------------
-- A rare's look is what can always be read, its level and rank; its key is its
-- name, or the look when the name is hidden. Two rares can share a look, so a
-- hidden one is news only when more of that look are in view than were named.
local function Note(unit, plate)
    local ok, name = pcall(UnitName, unit)
    if not ok then name = nil end
    local hidden = Secret(name) and true or false
    if not hidden and (type(name) ~= "string" or name == "") then name = nil end
    local look = ("?%s|%s"):format(tostring(Safe(UnitLevel, unit)), tostring(Safe(UnitClassification, unit)))
    local key = not hidden and name or look
    if plate then live[unit] = { key, look } end
    local t, alike = GetTime(), 0
    for _, r in pairs(live) do if r[2] == look then alike = alike + 1 end end
    local function Fresh(k) return not seen[k] or t - seen[k] >= AGAIN end
    if Fresh(look) then named[look] = 0 end
    local news
    if key == look then news = math.max(1, alike) > named[look] else news = Fresh(key) end
    seen[key], seen[look] = t, t
    if news then
        named[look] = named[look] + 1
        Announce(name, hidden)
    end
end

function HR.OnPlate(unit, shown)
    if type(unit) ~= "string" then return end
    Unmark(unit)
    if not shown or not HR.On() or not InDungeon() or not IsRare(unit) then return end
    pcall(Mark, unit)
    Note(unit, true)
end

function HR.OnUnit(unit)
    if HR.On() and InDungeon() and IsRare(unit) then Note(unit, false) end
end

function HR.Reset()
    for unit in pairs(marks) do marks[unit]:Hide() end
    marks, live, seen, named, queue = {}, {}, {}, {}, {}
    if now then Next() end
end

-- Twice a second while a rare is in view: the dead lose their star.
local function Watch()
    for unit, r in pairs(live) do
        if IsRare(unit) then
            seen[r[1]], seen[r[2]] = GetTime(), GetTime()
        else
            -- a dead one makes room: the next of its look is news
            if Safe(UnitIsDead, unit) == true then named[r[2]] = math.max(0, (named[r[2]] or 0) - 1) end
            Unmark(unit)
        end
    end
end
HR._Watch = Watch

-- Turned on or off: what's in view now.
function HR.Set(on)
    if not ns.cfg then return end
    ns.cfg.dgRares = on and true or false
    HR.Reset()
    local ok, plates = pcall(C_NamePlate.GetNamePlates)
    if on and ok and type(plates) == "table" then
        for _, plate in ipairs(plates) do
            local uf = type(plate.UnitFrame) == "table" and plate.UnitFrame or nil
            local unit = plate.namePlateUnitToken or (uf and uf.unit)
            if unit then HR.OnPlate(unit, true) end
        end
    end
    Refresh()
end

local ev = CreateFrame("Frame")
for _, e in ipairs({ "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED",
    "UPDATE_MOUSEOVER_UNIT", "PLAYER_ENTERING_WORLD" }) do ev:RegisterEvent(e) end
ev:SetScript("OnEvent", function(_, e, unit)
    if e == "NAME_PLATE_UNIT_ADDED" then HR.OnPlate(unit, true)
    elseif e == "NAME_PLATE_UNIT_REMOVED" then HR.OnPlate(unit, false)
    elseif e == "PLAYER_TARGET_CHANGED" then HR.OnUnit("target")
    elseif e == "UPDATE_MOUSEOVER_UNIT" then HR.OnUnit("mouseover")
    else HR.Reset() end
end)
if C_Timer and C_Timer.NewTicker then
    C_Timer.NewTicker(0.5, function() if next(live) then pcall(Watch) end end)
end
