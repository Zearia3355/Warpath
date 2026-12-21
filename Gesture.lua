-- Warpath: Gesture
-- 3.10 / 3.10.3: raise a mug to a companion — Tight Clink-Off-The-HUD (1.42 s),
-- multi-mug burst coalescing with chain-clinks (0.78 s), display queue,
-- hover-pause, received-only global Mug Pip, and quiet offers.
--
-- Style guide 6b: dark tooltip face (0.05, 0.03, 0.02, 0.85), thin gold edge
-- (1, 0.82, 0, 0.9), Blizzard game fonts, grey (0.63) secondary text, warm
-- amber/gold highlights (no neon green, never lighten toward white).
local ADDON, ns = ...
local S = ns.S

local G = {}
ns.Gesture = G
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\hud\\"
local W, OFFER_H, ARRIVE_H = 210, 90, 76
local ICON, TX = 36, 52
G.ICON = ICON
local OFFER_FOR, ARRIVE_FOR = 10, 15
local GREY = { 0.63, 0.63, 0.63 }
local OFFER_EDGE = { 0.78, 0.64, 0.28, 0.85 }
local ARRIVE_EDGE = { 1.00, 0.82, 0.00, 0.90 }
local AMBER_FLASH = { 1.00, 0.78, 0.22, 1.00 }
local SOUND_GAP = 2.0
G.MAX_QUEUE = 10
G.TIP_ROWS = 5

-- Sounds (quiet clink; keg is a file id behind cfg.sound).
ns.SOUNDS = ns.SOUNDS or {}
ns.SOUNDS.mug = {
    offer = { "PUT_DOWN_GEMS", 1204 },
    { "PICK_UP_GEMS", 1221 },        -- one mug lands
    { "PUT_DOWN_GEMS", 1204 },       -- two mugs
    { file = 567567 },               -- a keg
}
local function Play(s)
    if not (s and ns.cfg and ns.cfg.sound) then return end
    if s.file then
        if PlaySoundFile then pcall(PlaySoundFile, s.file, "SFX") end
    elseif ns.UISound then
        ns.UISound(s[1], s[2])
    end
end
G.Play = Play

function G.EmoteWords()
    local t = ns.Mugs and ns.Mugs.EmoteToken and ns.Mugs.EmoteToken() or "TOAST"
    if t == "TOAST" then return "Your character raises a toast (/toast)" end
    if t == "DRINK" then return "Your character raises a drink to them (/drink)" end
    return "Your character plays /" .. t:lower() .. " at them"
end

function G.Count(kind, what)
    local M = ns.Mugs
    if not (M and kind) then return end
    if what == "raised" or what == "declined" then M.Answered(kind, what) else M.Count(kind, what) end
end

local function FirstName(name)
    if ns.Mugs and ns.Mugs.FirstName then return ns.Mugs.FirstName(name) or "?" end
    return (name and (name:match("^%s*(%S+)") or name)) or "?"
end

local function Inked(name, class)
    local r, g, b = 1, 0.82, 0
    if class and ns.ClassColor then r, g, b = ns.ClassColor(class) end
    return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end

local function Ago(t)
    if type(t) ~= "number" then return "" end
    local d = math.max(0, time() - t)
    if d < 60 then return "just now" end
    if d < 3600 then return math.floor(d / 60) .. "m ago" end
    if d < 86400 then return math.floor(d / 3600) .. "h ago" end
    return math.floor(d / 86400) .. "d ago"
end

-- Active primary overlay (War Table, Dungeon, Raid, BG), or nil when hidden.
local function ActiveHUD()
    if ns.ActiveHUD then return ns.ActiveHUD() end
    return (S.hud and S.hud:IsShown()) and S.hud or nil
end

-- Restore a frame's border colour through the right rule after a flash.
local function RestoreBorder(f)
    if not (f and f.SetBackdropBorderColor) then return end
    if f == S.hud and ns.SightRefresh then
        ns.SightRefresh()
    elseif f == G.offer then
        f:SetBackdropBorderColor(unpack(OFFER_EDGE))
    elseif f.DefaultBorder then
        f:DefaultBorder()
    else
        f:SetBackdropBorderColor(unpack(ARRIVE_EDGE))
    end
end

-- Physical horizontal nudge (left then spring back) without touching saved coords
-- or mutating scale (SetScale shifts anchored SetPoint offsets in WoW).
local nudges = {}
local nudgeFrame
local function CancelNudge(f)
    local st = f and nudges[f]
    if not st then return end
    nudges[f] = nil
    if st.base and not f.dragging then
        f:ClearAllPoints()
        f:SetPoint(st.base[1], st.base[2], st.base[3], st.base[4] or 0, st.base[5] or 0)
    end
    RestoreBorder(f)
    if not next(nudges) and nudgeFrame then nudgeFrame:Hide() end
end
local function StepNudges(el)
    for f, st in pairs(nudges) do
        st.t = st.t + el
        local dur = st.dur or 0.22
        if f.dragging or (st.base and not f:IsShown()) or st.t >= dur then
            CancelNudge(f)
        else
            local u = st.t / dur
            local damp = (1 - u) * (1 - u)
            local dx = -st.dist * math.cos(u * math.pi * 2.2) * damp
            if st.base then
                f:ClearAllPoints()
                f:SetPoint(st.base[1], st.base[2], st.base[3], (st.base[4] or 0) + dx, st.base[5] or 0)
            end
        end
    end
    if not next(nudges) and nudgeFrame then nudgeFrame:Hide() end
end

local function Nudge(f, dist)
    if not f or f.dragging or f.phase == "in" or f.phase == "out" then return end
    if InCombatLockdown and InCombatLockdown() and f:IsProtected() then return end
    local existing = nudges[f]
    local base = existing and existing.base or nil
    if not base and f.GetPoint then
        local p, rel, rp, x, y = f:GetPoint(1)
        if p then base = { p, rel, rp, x or 0, y or 0 } end
    end
    nudges[f] = { t = 0, dur = 0.24, dist = dist or 3, base = base }
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(unpack(AMBER_FLASH)) end
    if not nudgeFrame then
        nudgeFrame = CreateFrame("Frame")
        nudgeFrame:SetScript("OnUpdate", function(_, el) StepNudges(el) end)
    end
    nudgeFrame:Show()
end

local function ScreenScale(f)
    return (ns.Boxes and ns.Boxes.K and ns.Boxes.K(f)) or 1
end

---------------------------------------------------------------------------
-- Shared card builder & docking
---------------------------------------------------------------------------
local function Block(name, h, edge)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(W, h)
    f:SetClampedToScreen(true)
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.90)
    f:SetBackdropBorderColor(unpack(edge or ARRIVE_EDGE))
    f.icon = f:CreateTexture(nil, "ARTWORK")
    f.icon:SetTexture(ART .. "mug")
    f.icon:SetSize(ICON, ICON)
    f.icon:SetPoint("TOPLEFT", 9, -8)
    local function Text(template, y, w)
        local fs = f:CreateFontString(nil, "ARTWORK", template)
        fs:SetPoint("TOPLEFT", TX, y)
        fs:SetWidth(w or (W - TX - 10))
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(false)
        return fs
    end
    f.Text = Text
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetColorTexture(AMBER_FLASH[1], AMBER_FLASH[2], AMBER_FLASH[3], 0.85)
    f.bar:SetHeight(2)
    f.bar:SetPoint("BOTTOMLEFT", 8, 5)
    f.count = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.count:SetPoint("TOPRIGHT", -10, -11)
    f.count:SetTextColor(unpack(GREY))
    f:Hide()
    if ns.Boxes then ns.Boxes.Register(f) end
    return f
end

local function Button(f, label, w, point, x)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(w or 112, 20)
    b:SetPoint(point or "BOTTOMRIGHT", x or -10, 9)
    b:SetText(label)
    return b
end

local LINE, SMALL_LINE = 16, 12
local function Lines(fs)
    local n = fs.GetNumLines and fs:GetNumLines()
    if type(n) == "number" and n >= 1 then return n end
    local h = fs:GetStringHeight() or 0
    return math.max(1, math.floor((h + 4) / LINE + 0.5))
end
G.Lines = Lines

local function Dock(f)
    local Bx = ns.Boxes
    if Bx and Bx.Place(f) then return end
    local anchor = ActiveHUD()
    local fallback = S.hud
    local ref = anchor or fallback
    if not ref then return end
    local function K(x) return Bx and Bx.K(x) or 1 end
    local function Edge(x, v) return v and v * K(x) end
    local low, lowB = ref, Edge(ref, anchor and ref:GetBottom() or ref:GetTop())
    for _, n in ipairs({ "WarpathGrudgeOffer", "WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer" }) do
        local b = _G[n]
        if b and b ~= f and b:IsShown() and b.phase ~= "out" and not (f:GetName() == "WarpathMugOffer" and n == "WarpathMugOffer")
            and not (Bx and not Bx.Joined(b)) then
            local bot = Edge(b, b:GetBottom())
            if bot and (not lowB or bot < lowB) then low, lowB = b, bot end
        end
    end
    local k = K(f)
    f:ClearAllPoints()
    if low == ref and not anchor then
        f:SetPoint("TOPLEFT", ref, "TOPLEFT", 0, 0)
    elseif lowB and lowB < f:GetHeight() * k + 6 then
        f:SetPoint("BOTTOMLEFT", ref, "TOPLEFT", 0, 3 / k)
    else
        f:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, -3 / k)
    end
end

local IN_T, OUT_T, GLIDE_DX = 0.24, 0.25, 26
local function Place(f, dx)
    if not f.home then return end
    local p, rel, rp, x, y = unpack(f.home)
    f:ClearAllPoints()
    f:SetPoint(p, rel, rp, (x or 0) + dx, y or 0)
end

local UNHOOK = { "WarpathMugOffer", "WarpathMugArrive", "WarpathGrudgeOffer", "WarpathAllyAsk", "WarpathGrudgeSight", "WarpathMugCounter", "WarpathSightings" }
local function Unhook(f)
    local hud = ActiveHUD() or S.hud
    local top = hud and hud:GetTop()
    for _, n in ipairs(UNHOOK) do
        local o = _G[n]
        if o and o ~= f and o:IsShown() and hud and top and select(2, o:GetPoint()) == f then
            local Bx = ns.Boxes
            local ko, kh = Bx and Bx.K(o) or 1, Bx and Bx.K(hud) or 1
            local oTop = (o:GetTop() and o:GetTop() * ko) or top * kh
            local oLeft, hLeft = o:GetLeft(), hud:GetLeft()
            o:ClearAllPoints()
            o:SetPoint("TOPLEFT", hud, "TOPLEFT", (oLeft and hLeft) and (oLeft * ko - hLeft * kh) / ko or 0, (oTop - top * kh) / ko)
            if o.home then o.home = { o:GetPoint() } end
        end
    end
end
G.Unhook = Unhook

local ShowNextQueued -- forward declaration
local function Leave(f)
    if f.phase == "out" then return end
    CancelNudge(f)
    if f.float then f.float:Hide() end
    if f == G.arrive then f.state = "leaving" end
    f.phase, f.pt = "out", 0
    Unhook(f)
end

-- Match a docked mug card's width to the active primary HUD (War Table,
-- Dungeon, Raid, or BG) so cards sit flush edge to edge.
local function SyncCardWidth(f)
    if not f then return W end
    local Bx = ns.Boxes
    local joined = not (Bx and Bx.Joined) or Bx.Joined(f)
    local anchor = joined and ActiveHUD() or nil
    local aw = anchor and anchor.GetWidth and anchor:GetWidth() or nil
    if type(aw) == "number" and Bx and Bx.K then
        local fk = Bx.K(f)
        if fk and fk > 0 then aw = aw * Bx.K(anchor) / fk end
    end
    local w = (type(aw) == "number" and aw >= W) and math.floor(aw + 0.5) or W
    f.cardW = w
    f:SetWidth(w)
    if f.line and type(f.line) == "table" and f.line.SetWidth then f.line:SetWidth(w - TX - 10) end
    if f.why and type(f.why) == "table" and f.why.SetWidth then f.why:SetWidth(w - TX - 10) end
    if f.bar then
        local frac = (f.maxLeft and f.maxLeft > 0 and f.left) and math.max(0, math.min(1, f.left / f.maxLeft)) or 1
        f.bar:SetWidth(math.max(1, (w - 16) * frac))
    end
    return w
end

local function Timer(f, secs, onTimeUp, opts)
    opts = opts or {}
    f.home = { f:GetPoint() }
    f.left, f.maxLeft, f.phase, f.pt = secs, secs, "in", 0
    local startDx = opts.glideRight and -GLIDE_DX or -26
    Place(f, startDx)
    if opts.hideCount then
        f.count:SetText("")
    else
        f.count:SetText(secs .. (f.countS or ""))
    end
    f.bar:SetWidth((f.cardW or W) - 16)
    f:SetScript("OnUpdate", function(self, el)
        self.pt = self.pt + el
        if self.phase == "in" then
            local u = math.min(1, self.pt / IN_T)
            local e = 1 - (1 - u) ^ 3
            local settle = opts.elastic and (5 * math.sin(math.pi * u) * (1 - u)) or 0
            Place(self, startDx * (1 - e) + settle)
            self:SetAlpha(u)
            if u >= 1 then
                Place(self, 0)
                self:SetAlpha(1)
                self.phase, self.pt = "wait", 0
                if not opts.quiet and not opts.noFlash then
                    Play(ns.SOUNDS.mug.offer)
                    if G.Clink then G.Clink(self.icon, 36, 4) end
                end
            end
        elseif self.phase == "wait" then
            if self.sample or self.hovered then el = 0 end
            self.left = self.left - el
            if opts.hideCount then
                self.count:SetText("")
            else
                self.count:SetText(math.max(1, math.ceil(self.left)) .. (self.countS or ""))
            end
            self.bar:SetWidth(math.max(1, ((self.cardW or W) - 16) * self.left / (self.maxLeft or secs)))
            if self.left <= 0 then
                if onTimeUp then onTimeUp() end
                Leave(self)
            end
        else -- out
            local u = math.min(1, self.pt / OUT_T)
            Place(self, -18 * u * u)
            self:SetAlpha(1 - u)
            if u >= 1 then
                Place(self, 0)
                self.phase = nil
                if self == G.arrive then self.state = "idle" end
                if self.float then self.float:Hide() end
                self:Hide()
                self:SetAlpha(1)
                self:SetScript("OnUpdate", nil)
                if ns.Boxes then ns.Boxes.Relayout() elseif G.Redock then G.Redock() end
                if self == G.arrive and ShowNextQueued then ShowNextQueued() end
            end
        end
    end)
end
G.Leave = Leave

---------------------------------------------------------------------------
-- Offer (quiet prompt — no flying mug, no HUD nudge, no starburst/foam)
---------------------------------------------------------------------------
local offer
local function CreateOffer()
    offer = Block("WarpathMugOffer", OFFER_H, OFFER_EDGE)
    G.offer = offer
    offer.line = offer.Text("GameFontNormal", -9)
    do local font, _, flags = GameFontNormal:GetFont() offer.line:SetFont(font, 14, flags) end
    offer.line:SetWordWrap(true)
    offer.raise = Button(offer, "Raise a mug", 112, "BOTTOMLEFT", 10)
    offer.countS = " s"
    offer.count:ClearAllPoints()
    offer.count:SetPoint("TOP", offer.icon, "BOTTOM", 0, -1)
    offer.raise:SetScript("OnClick", function()
        if offer.sample or offer.answered then return end
        offer.answered = true
        G.Count(offer.kind, "raised")
        G.Raise(offer.who, offer.why, nil, offer.tier, offer.kind, offer.detail)
        Leave(offer)
    end)
    offer.no = Button(offer, "Not now", 74, "BOTTOMRIGHT", -10)
    offer.no:SetScript("OnClick", function()
        if offer.sample or offer.answered then return end
        offer.answered = true
        G.Count(offer.kind, "declined")
        Leave(offer)
    end)
    offer:EnableMouse(true)
    offer:SetScript("OnEnter", function(self)
        self.hovered = true
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Raise a mug to " .. (self.who and self.who.name or "?"), 1, 0.82, 0)
        GameTooltip:AddLine(G.EmoteWords() .. ", and a mug lands on their screen.", 1, 1, 1, true)
        GameTooltip:AddLine("Paused while hovering · expires in 10 s.", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    offer:SetScript("OnLeave", function(self)
        self.hovered = false
        GameTooltip_Hide()
    end)
end

function G.Offer(who, why, tier, kind, detail, sample)
    if (InCombatLockdown and InCombatLockdown()) or not (ActiveHUD() or S.hud) then return false end
    if not offer then CreateOffer() end
    CancelNudge(offer)
    offer.sample = sample and true or nil
    offer.answered = nil
    offer.hovered = false
    offer.who, offer.why, offer.tier, offer.kind, offer.detail = who, why, tier, kind, detail
    offer.icon:SetTexture(ART .. (G.TIER[tier or 1] or G.TIER[1]).tex)
    offer:SetBackdropBorderColor(unpack(OFFER_EDGE))
    offer.raise:SetText(({ "Raise a mug", "Raise two mugs", "Roll out a keg" })[tier or 1] or "Raise a mug")
    local first = FirstName(who.name)
    local at, to = why:find(first, 1, true)
    offer.line:SetText(at and (why:sub(1, at - 1) .. Inked(first, who.class) .. why:sub(to + 1)) or why)
    SyncCardWidth(offer)
    offer:SetHeight(math.max(OFFER_H, 9 + Lines(offer.line) * LINE + 8 + 29))
    offer:Show()
    Dock(offer)
    if not sample then G.Count(offer.kind, "offered") end
    Timer(offer, OFFER_FOR, function() if not offer.sample then G.Count(offer.kind, "timed out") end end, { quiet = true })
    G.Redock()
    return true
end

---------------------------------------------------------------------------
-- Shared Interactive Mug Pip (for War Table, Dungeon, Raid, BG HUDs)
---------------------------------------------------------------------------
local pips = {}
G.pips = pips

local function TargetCompanion()
    if not (UnitExists and UnitIsPlayer and UnitExists("target") and UnitIsPlayer("target")) then return nil end
    if UnitIsUnit and UnitIsUnit("target", "player") then return nil end
    local name = (ns.FullName and ns.FullName("target")) or (UnitName and UnitName("target"))
    if type(name) ~= "string" or name == "" or (ns.Secret and ns.Secret(name)) then return nil end
    local M = ns.Mugs
    if not (M and M.Companion and M.HasWarpath) then return nil end
    if not (M.Companion(name) and M.HasWarpath(name)) then return nil end
    local _, cls = UnitClass("target")
    return { name = (ns.DisplayName and ns.DisplayName(name)) or name, class = type(cls) == "string" and cls or nil }
end
G.TargetCompanion = TargetCompanion

local function PopPip(p)
    if not p then return end
    p.popT = 0
    if p.t and p.t.SetVertexColor then p.t:SetVertexColor(1, 0.90, 0.35) end
    p:SetScript("OnUpdate", function(self, el)
        self.popT = (self.popT or 0) + el
        local u = math.min(1, self.popT / 0.28)
        local sc = 1 + 0.38 * math.sin(math.pi * u) * (1 - 0.3 * u)
        if self.t then self.t:SetSize(16 * sc, 16 * sc) end
        if u >= 1 then
            if self.t then
                self.t:SetSize(16, 16)
                local who = TargetCompanion()
                if who and self.t.SetVertexColor then self.t:SetVertexColor(1, 0.85, 0.25)
                elseif self.t.SetVertexColor then self.t:SetVertexColor(1, 1, 1) end
            end
            self:SetScript("OnUpdate", nil)
        end
    end)
end
G.PopPip = PopPip

-- Find the currently active pip (for flying mug landing)
local function ActivePip()
    local hud = ActiveHUD()
    if hud and pips[hud] then return pips[hud] end
    if G.pip then return G.pip end
end

local function PipPos(targetPip)
    local p = targetPip or ActivePip()
    if p and p:IsShown() then
        local l, t, b = p:GetLeft(), p:GetTop(), p:GetBottom()
        local k = ScreenScale(p)
        if l and t and b then return (l + 8) * k, ((t + b) / 2) * k end
    end
    local hud = ActiveHUD() or S.hud
    if hud then
        local k = ScreenScale(hud)
        local tt = hud.title
        local rx = (tt and tt:GetRight()) or ((hud:GetLeft() or 0) + 60)
        return (rx + 6) * k, ((hud:GetTop() or 0) - 18) * k
    end
    return 0, 0
end

local function Mates()
    local list = {}
    for _, p in pairs(ns.Mugs and ns.Mugs.Pairs() or {}) do
        local n = p.r or 0
        if n > 0 and p.n then list[#list + 1] = { name = p.n, class = p.c, n = n } end
    end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    return list
end
G.Mates = Mates

G.raised = {}
local function Campaign()
    local c = ns.db and ns.db.campaign
    if type(c) ~= "table" then return G.raised end
    c.mugs = type(c.mugs) == "table" and c.mugs or {}
    return c.mugs
end

local function ShortReason(s, maxLen)
    s = tostring(s or "")
    maxLen = maxLen or 28
    if #s <= maxLen then return s end
    return s:sub(1, maxLen - 3) .. "..."
end

-- Build up to 5 recent mug lines, folding reciprocated replies into the
-- originating mug so each exchange reads clearly on one line.
local function RecentRows(M, log)
    local entries = {}
    for i = 1, #log do
        local e = M.ReadLog(i)
        if e then entries[#entries + 1] = e end
    end
    local used = {}
    local rows = {}
    for i = #entries, 1, -1 do
        if not used[i] then
            local e = entries[i]
            local ek = M.Key and M.Key(e.who) or tostring(e.who or ""):lower()
            local status = nil
            if e.back then
                -- Try to pair this reply with the immediately preceding opposite-direction mug
                local paired = nil
                for j = i - 1, math.max(1, i - 12), -1 do
                    if not used[j] then
                        local o = entries[j]
                        local ok = M.Key and M.Key(o.who) or tostring(o.who or ""):lower()
                        if ok == ek and o.dir ~= e.dir and not o.back and math.abs((e.t or 0) - (o.t or 0)) <= 600 then
                            paired = j
                            break
                        end
                    end
                end
                if paired then
                    used[paired] = true
                    local orig = entries[paired]
                    rows[#rows + 1] = {
                        dir = orig.dir, who = orig.who, kind = orig.kind, detail = orig.detail,
                        t = e.t, status = orig.dir == "g" and "cheered back" or "raised back",
                    }
                else
                    rows[#rows + 1] = {
                        dir = e.dir, who = e.who, kind = e.kind, detail = e.detail,
                        t = e.t, status = e.dir == "r" and "cheers back" or "raised back",
                    }
                end
            else
                -- Older 6-field log entries lack e.back; detect close opposite-direction pairs within BACK_WAIT
                for j = i - 1, math.max(1, i - 6), -1 do
                    if not used[j] then
                        local o = entries[j]
                        local ok = M.Key and M.Key(o.who) or tostring(o.who or ""):lower()
                        if ok == ek and o.dir ~= e.dir and not o.back and math.abs((e.t or 0) - (o.t or 0)) <= (M.BACK_WAIT or 120) then
                            used[j] = true
                            status = o.dir == "g" and "cheered back" or "raised back"
                            e = o
                            break
                        end
                    end
                end
                rows[#rows + 1] = {
                    dir = e.dir, who = e.who, kind = e.kind, detail = e.detail,
                    t = entries[i].t, status = status,
                }
            end
            if #rows >= 5 then break end
        end
    end
    return rows
end

function G.CounterTip(self)
    local M = ns.Mugs
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local tgt = TargetCompanion()
    if tgt and M then
        local ok, left = M.CanSendManual(tgt.name)
        if ok then
            GameTooltip:AddLine("Click to raise a mug to " .. FirstName(tgt.name), 1, 0.82, 0)
        else
            GameTooltip:AddLine(("Cooldown for %s (%ds)"):format(FirstName(tgt.name), left), 0.63, 0.63, 0.63)
        end
        GameTooltip:AddLine(" ")
    end
    GameTooltip:AddLine("Mugs received, all time", 1, 0.82, 0)
    local charT = M and M.CharTotal and M.CharTotal() or 0
    local allT = M and M.Total and M.Total() or 0
    local charSent = 0
    for _, p in pairs(M and M.Pairs and M.Pairs() or {}) do charSent = charSent + (p.g or 0) end
    GameTooltip:AddLine(("This character: %d · All characters: %d"):format(charT, allT), 0.82, 0.78, 0.70)
    if charSent > 0 then
        GameTooltip:AddLine(("Raised by this character: %d"):format(charSent), 0.63, 0.63, 0.63)
    end
    local camp = 0
    for _, x in pairs(G.raised) do if type(x) == "table" then camp = camp + (x.n or 0) end end
    if camp > 0 then GameTooltip:AddLine(("This campaign: %d"):format(camp), 0.63, 0.63, 0.63) end
    -- Recent 5 mugs from this character's log (clean two-column layout, no broken arrow glyphs)
    local log = ns.db and ns.db.mugs and ns.db.mugs.log
    if M and M.ReadLog and type(log) == "table" and #log > 0 then
        local rows = RecentRows(M, log)
        if #rows > 0 then
            GameTooltip:AddLine(" ")
            GameTooltip:AddLine("Recent", 1, 0.82, 0)
            local pairsTbl = M.Pairs and M.Pairs() or {}
            for _, r in ipairs(rows) do
                local _, _, why = M.Words(r.kind, r.detail)
                local reason = ShortReason(G.Headline(why or "A toast"), 26)
                local pk = M.Key and M.Key(r.who) or ""
                local cls = pairsTbl[pk] and pairsTbl[pk].c or nil
                local who = cls and Inked(FirstName(r.who), cls) or FirstName(r.who)
                local dirTag = r.dir == "r" and "|cffffd100From|r " or "|cffa1a1a1To|r "
                local left = dirTag .. who .. " |cffa1a1a1·|r " .. reason
                local right = r.status and ("|cffffc738" .. r.status .. "|r · " .. Ago(r.t)) or Ago(r.t)
                GameTooltip:AddDoubleLine(left, right, 0.90, 0.86, 0.78, 0.63, 0.63, 0.63)
            end
        end
    end
    -- Top 5 companions (this character, received)
    local list = Mates()
    if #list > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine("Top companions", 1, 0.82, 0)
        for i, e in ipairs(list) do
            if i > G.TIP_ROWS then
                GameTooltip:AddLine(("and %d more"):format(#list - G.TIP_ROWS), 0.63, 0.63, 0.63)
                break
            end
            GameTooltip:AddDoubleLine(Inked(e.name, e.class), tostring(e.n), 1, 1, 1, 1, 1, 1)
        end
    end
    GameTooltip:Show()
end

local function SizePip(p)
    if not p then return end
    local nw = (p.n and p.n.GetStringWidth and p.n:GetStringWidth()) or 10
    local qw = (p.q and p.q:IsShown() and p.q.GetStringWidth and (p.q:GetStringWidth() + 4)) or 0
    p:SetSize(math.max(16, 16 + 3 + nw + qw + 2), 18)
end

function G.AttachPip(hud, anchor, xOff)
    if not hud then return nil end
    if pips[hud] then return pips[hud] end
    local name = hud == S.hud and "WarpathMugPip" or nil
    local p = CreateFrame("Button", name, hud)
    p:SetSize(28, 18)
    p:SetPoint("LEFT", anchor or hud.title, "RIGHT", xOff or 6, 1)
    p.t = p:CreateTexture(nil, "ARTWORK")
    p.t:SetPoint("LEFT", p, "LEFT", 0, 0)
    p.t:SetSize(16, 16)
    p.t:SetTexture(ART .. "mug")
    p.ring = p:CreateTexture(nil, "OVERLAY")
    p.ring:SetTexture(ART .. "ring")
    p.ring:SetBlendMode("ADD")
    p.ring:SetVertexColor(1, 0.82, 0, 0.75)
    p.ring:SetPoint("CENTER", p.t, "CENTER", 0, 0)
    p.ring:SetSize(22, 22)
    p.ring:Hide()
    p.n = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    p.n:SetPoint("LEFT", p.t, "RIGHT", 3, -1)
    p.n:SetTextColor(unpack(GREY))
    p.q = p:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    p.q:SetPoint("LEFT", p.n, "RIGHT", 4, 0)
    p.q:SetTextColor(1.00, 0.78, 0.22)
    p.q:Hide()
    p:EnableMouse(true)
    p:RegisterForClicks("LeftButtonUp")
    p:SetScript("OnClick", function()
        local who = TargetCompanion()
        local M = ns.Mugs
        if not (who and M) then return end
        local ok, left = M.CanSendManual(who.name)
        if not ok then
            if ns.Print then ns.Print(("You just raised a mug to %s. Wait %ds."):format(FirstName(who.name), left)) end
            return
        end
        G.Raise(who, nil, false, 1, "toast", "", false)
        G.CounterRefresh()
    end)
    p:SetScript("OnMouseWheel", function(_, d)
        if ns.Boxes and ns.Boxes.Wheel then ns.Boxes.Wheel(hud, d) end
    end)
    p:SetScript("OnEnter", function(self)
        if ns.Boxes and ns.Boxes.Hover then ns.Boxes.Hover(hud) end
        if TargetCompanion() and self.ring then self.ring:Show() end
        G.CounterTip(self)
    end)
    p:SetScript("OnLeave", function(self)
        if ns.Boxes and ns.Boxes.Unhover then ns.Boxes.Unhover(hud) end
        if self.ring then self.ring:Hide() end
        GameTooltip_Hide()
    end)
    pips[hud] = p
    if hud == S.hud then G.pip = p end
    return p
end

---------------------------------------------------------------------------
-- Floating counter strip (HUD-hidden fallback)
---------------------------------------------------------------------------
local counter, pip
G.COUNTER_W, G.COUNTER_H = W, 44

local function CreateCounter()
    counter = CreateFrame("Frame", "WarpathMugCounter", UIParent, "BackdropTemplate")
    counter:SetSize(G.COUNTER_W, G.COUNTER_H)
    counter:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    counter:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    counter:SetBackdropBorderColor(1, 0.82, 0, 0.9)
    counter.t = counter:CreateTexture(nil, "ARTWORK")
    counter.t:SetSize(28, 28)
    counter.t:SetPoint("LEFT", 10, 0)
    counter.t:SetTexture(ART .. "mug")
    counter.n = counter:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    counter.n:SetTextColor(1, 1, 1)
    counter.n:SetPoint("LEFT", counter.t, "RIGHT", 8, 0)
    counter.top = counter:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    counter.top:SetTextColor(unpack(GREY))
    counter.top:SetPoint("LEFT", counter.n, "RIGHT", 8, -1)
    counter.top:SetJustifyH("LEFT")
    counter.top:SetWordWrap(false)
    counter:EnableMouse(true)
    counter:SetScript("OnEnter", function(self) G.CounterTip(self) end)
    counter:SetScript("OnLeave", GameTooltip_Hide)
    counter:Hide()
    G.counter = counter
    if ns.Boxes then ns.Boxes.Register(counter, { solo = true }) end
    return counter
end

function G.CounterRefresh()
    local total = (ns.Tour and ns.Tour.Sample("mugs")) or (ns.Mugs and ns.Mugs.Total() or 0)
    local queued = ns.Mugs and ns.Mugs.QueuedCount and ns.Mugs.QueuedCount() or 0
    local tgt = TargetCompanion()
    local showPip = total > 0 or queued > 0 or tgt ~= nil
    local okTgt = tgt and ns.Mugs and ns.Mugs.CanSendManual(tgt.name)
    if S.hud and S.hud.title and not pips[S.hud] then
        pip = G.AttachPip(S.hud, S.hud.title, 6)
    end
    for hud, p in pairs(pips) do
        if showPip and hud:IsShown() then
            p.n:SetText(tostring(total))
            if p.q then
                if queued > 0 then
                    p.q:SetText("+" .. queued)
                    p.q:Show()
                else
                    p.q:Hide()
                end
            end
            if p.t and p.t.SetVertexColor then
                if okTgt then p.t:SetVertexColor(1, 0.88, 0.25)
                else p.t:SetVertexColor(1, 1, 1) end
            end
            p:Show()
            p.t:SetShown(not G.hidePip)
            SizePip(p)
        else
            p:Hide()
        end
    end
    local anchor = ActiveHUD()
    local busy = (offer and offer:IsShown()) or (G.arrive and G.arrive:IsShown())
    if total <= 0 and not busy then
        if counter then counter:Hide() end
        return
    end
    local c = counter or CreateCounter()
    c.n:SetText(total == 1 and "1 mug" or (total .. " mugs"))
    local mates = Mates()
    local top = mates[1]
    local first = top and FirstName(top.name)
    c.top:SetText(first and ("\194\183  " .. (#mates > 1 and "top: " or "with ") .. Inked(first, top.class)) or "")
    local room = G.COUNTER_W - 10 - 28 - 8 - (c.n:GetStringWidth() or 0) - 8 - 12
    c.top:SetWidth(math.max(1, room))
    if (c.top:GetStringWidth() or 0) > room then c.top:SetText("") end
    c:SetShown(not anchor and busy and true or false)
    if S.hud and not c.dragging and not (ns.Boxes and ns.Boxes.Place(c)) then
        c:ClearAllPoints()
        c:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 3 / (ns.Boxes and ns.Boxes.K(c) or 1))
    end
    c.t:SetShown(not G.hidePip)
end

-- Listen for target changes so the Mug Pip lights up immediately
do
    local tev = CreateFrame("Frame")
    tev:RegisterEvent("PLAYER_TARGET_CHANGED")
    tev:SetScript("OnEvent", function()
        if next(pips) then pcall(G.CounterRefresh) end
    end)
end

---------------------------------------------------------------------------
-- Coalescing Arrivals, Display Queue, Tight Clink-Off-The-HUD & Chain Clinks
---------------------------------------------------------------------------
local arrive, fly, chainFly
local arriveQueue = {}
G.arriveQueue = arriveQueue
local drops, chainDrops = {}, {}

G.TIER = {
    { tex = "mug",  size = 54, mini = 44, burst = 74, drops = 6,  nudge = 3.0 },
    { tex = "mug2", size = 60, mini = 48, burst = 86, drops = 8,  nudge = 3.5 },
    { tex = "keg",  size = 68, mini = 52, burst = 98, drops = 10, nudge = 4.5 },
}

local function Rot(tex, deg)
    if tex and tex.SetRotation then tex:SetRotation(math.rad(deg)) end
end

local HEAD = {
    { "^for reaching (.+)$", "You reached %1!" },
    { "^for bringing them back$", "You brought them back" },
    { "^for the run in (.+)$", "Good run in %1" },
    { "^for the win in (.+)$", "You won %1!" },
    { "^for meeting again$", "Together again" },
    { "^for becoming allies$", "Allies now" },
    { "^for settling (.+)$", "Settled %1" },
    { "^for earning (.+)$", "Earned %1!" },
    { "^for your (.+)$", "Your %1!" },
    { "^for (%d.+)$", "%1!" },
}
function G.Headline(reason)
    reason = reason or ""
    if not reason:find("^for ") then return reason end
    for _, h in ipairs(HEAD) do
        local out, n = reason:gsub(h[1], h[2])
        if n > 0 then return out end
    end
    local rest = reason:sub(5)
    return rest:sub(1, 1):upper() .. rest:sub(2)
end

local function FormatSenders(senders, tier, back)
    local n = #senders
    if n == 0 then return "" end
    local function InkFirst(s) return Inked(FirstName(s.name), s.class) end
    if n == 1 then
        local s = senders[1]
        if back then return "One back from " .. InkFirst(s) end
        local prefix = ({ "A mug from ", "Two mugs from ", "A keg from " })[tier or 1] or "A mug from "
        return prefix .. InkFirst(s)
    end
    local noun = back and "cheers back from " or "mugs from "
    if n == 2 then
        return ("%d %s%s and %s"):format(n, noun, InkFirst(senders[1]), InkFirst(senders[2]))
    elseif n == 3 then
        return ("%d %s%s, %s and %s"):format(n, noun, InkFirst(senders[1]), InkFirst(senders[2]), InkFirst(senders[3]))
    else
        return ("%d %s%s, %s, %s +%d"):format(n, noun, InkFirst(senders[1]), InkFirst(senders[2]), InkFirst(senders[3]), n - 3)
    end
end
G.FormatSenders = FormatSenders

local function TierLabel(t)
    return t == 3 and "Keg" or t == 2 and "Two mugs" or "Mug"
end

local function SizeArriveCard()
    if not arrive then return end
    local more = (Lines(arrive.line) - 1) * LINE
    arrive.why:ClearAllPoints()
    arrive.why:SetPoint("TOPLEFT", TX, -27 - more)
    more = more + (Lines(arrive.why) - 1) * SMALL_LINE
    arrive:SetHeight((arrive.isBack and 54 or ARRIVE_H) + more)
end

local function UpdateQueueBadge()
    if not (arrive and arrive.qBadge) then return end
    local n = #arriveQueue
    if n > 0 then
        arrive.qBadge:SetText("+" .. n .. " more")
        arrive.qBadge:Show()
    else
        arrive.qBadge:Hide()
    end
end

local function UpdateStackBadge(pop)
    if not (arrive and arrive.stackBadge) then return end
    local n = arrive.senders and #arrive.senders or 1
    if n > 1 then
        arrive.stackBadge:SetText("×" .. n)
        arrive.stackBadge:Show()
        if pop and arrive.float then
            arrive.float:SetText("+1")
            arrive.float:Show()
            arrive.floatT = 0
        end
    else
        arrive.stackBadge:Hide()
    end
end

local ApplyArriveText -- forward declaration
function G.AnswerArrival(name, typed)
    if not (arrive and (arrive.state == "shown" or arrive:IsShown()) and arrive.senders and #arrive.senders > 0) or arrive.answered or arrive.isBack or arrive.sample then
        return false
    end
    local M = ns.Mugs
    local matchedIdx = nil
    if name and M then
        local want = M.Key(M.ResolveName and M.ResolveName(name) or name)
        for i, s in ipairs(arrive.senders) do
            if M.Key(s.name) == want then matchedIdx = i break end
        end
        if not matchedIdx then return false end
    end
    if matchedIdx and #arrive.senders > 1 then
        local s = table.remove(arrive.senders, matchedIdx)
        G.Raise({ name = s.name, class = s.class }, arrive.reason, true, s.tier or arrive.tier, arrive.kind, arrive.detail, typed)
        arrive.from = arrive.senders[1]
        if ApplyArriveText then ApplyArriveText() end
        return true
    end
    arrive.answered = true
    local list = matchedIdx and { arrive.senders[matchedIdx] } or arrive.senders
    for i, s in ipairs(list) do
        -- One emote total (first sender) and individual whispers back
        G.Raise({ name = s.name, class = s.class }, arrive.reason, true, s.tier or arrive.tier, arrive.kind, arrive.detail, typed or (i > 1))
    end
    Leave(arrive)
    return true
end

local function CreateArrive()
    arrive = Block("WarpathMugArrive", ARRIVE_H, ARRIVE_EDGE)
    G.arrive = arrive
    arrive.line = arrive.Text("GameFontNormal", -9)
    local font, _, flags = GameFontNormal:GetFont()
    arrive.line:SetFont(font, 14, flags)
    arrive.line:SetWordWrap(true)
    arrive.why = arrive.Text("GameFontHighlightSmall", -27)
    arrive.why:SetWordWrap(true)
    arrive.why:SetTextColor(unpack(GREY))
    arrive.count:ClearAllPoints()
    arrive.count:SetPoint("BOTTOMLEFT", 12, 13)
    arrive.countS = " s left"
    arrive.stackBadge = arrive:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrive.stackBadge:SetPoint("BOTTOMLEFT", arrive.icon, "BOTTOMRIGHT", -10, -2)
    arrive.stackBadge:SetTextColor(1, 0.82, 0)
    arrive.stackBadge:Hide()
    arrive.qBadge = arrive:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    arrive.qBadge:SetPoint("TOPRIGHT", -10, -8)
    arrive.qBadge:SetTextColor(unpack(GREY))
    arrive.qBadge:Hide()
    arrive.float = arrive:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    arrive.float:SetPoint("LEFT", arrive, "RIGHT", 6, 0)
    arrive.float:SetTextColor(1, 0.82, 0)
    arrive.float:Hide()
    arrive.back = Button(arrive, "Raise back")
    arrive.back:SetScript("OnClick", function()
        if arrive.sample then return end
        G.AnswerArrival()
    end)
    arrive:EnableMouse(true)
    arrive:SetScript("OnEnter", function(self)
        self.hovered = true
        if not self.senders or #self.senders == 0 then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if #self.senders == 1 then
            local s = self.senders[1]
            GameTooltip:AddLine(Inked(s.name, s.class))
        else
            GameTooltip:AddLine(("%d mugs"):format(#self.senders), 1, 0.82, 0)
            for _, s in ipairs(self.senders) do
                GameTooltip:AddDoubleLine(Inked(s.name, s.class), TierLabel(s.tier or 1), 1, 1, 1, 0.63, 0.63, 0.63)
            end
        end
        if self.reason and self.reason ~= "" then GameTooltip:AddLine(self.reason, 0.63, 0.63, 0.63) end
        GameTooltip:AddLine("Paused while hovering · Raise back plays " .. (ns.Mugs and ns.Mugs.EmoteSlash() or "/toast") .. ".", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    arrive:SetScript("OnLeave", function(self)
        self.hovered = false
        GameTooltip_Hide()
    end)
    arrive:SetScript("OnHide", function(self)
        if self.state == "shown" or self.state == "leaving" then
            self.state = "idle"
            self.phase = nil
            self:SetScript("OnUpdate", nil)
            if self.float then self.float:Hide() end
            CancelNudge(self)
        end
    end)
    arrive.state = "idle"
    -- Main flying mug (Tight Clink-Off-The-HUD, 1.42 s)
    fly = CreateFrame("Frame", "WarpathMugFly", UIParent)
    fly:SetFrameStrata("HIGH")
    fly:SetSize(54, 54)
    fly:EnableMouse(false)
    fly.mug = fly:CreateTexture(nil, "ARTWORK")
    fly.mug:SetAllPoints()
    fly.mug:SetTexture(ART .. "mug")
    fly.clink = fly:CreateTexture(nil, "OVERLAY")
    fly.clink:SetTexture(ART .. "clink")
    fly.clink:SetBlendMode("ADD")
    fly.clink:SetSize(74, 74)
    fly.clink:SetPoint("CENTER", fly, "LEFT", 4, 4)
    fly.clink:SetAlpha(0)
    fly:SetScript("OnHide", function(self)
        self:SetScript("OnUpdate", nil)
        if G.hidePip then
            G.hidePip = nil
            G.CounterRefresh()
        end
    end)
    fly:Hide()
    -- Chain-clink mini mug (0.78 s off the open toast card)
    chainFly = CreateFrame("Frame", "WarpathMugChainFly", UIParent)
    chainFly:SetFrameStrata("HIGH")
    chainFly:SetSize(44, 44)
    chainFly:EnableMouse(false)
    chainFly.mug = chainFly:CreateTexture(nil, "ARTWORK")
    chainFly.mug:SetAllPoints()
    chainFly.mug:SetTexture(ART .. "mug")
    chainFly.clink = chainFly:CreateTexture(nil, "OVERLAY")
    chainFly.clink:SetTexture(ART .. "clink")
    chainFly.clink:SetBlendMode("ADD")
    chainFly.clink:SetSize(56, 56)
    chainFly.clink:SetPoint("CENTER", chainFly, "LEFT", 4, 4)
    chainFly.clink:SetAlpha(0)
    chainFly:Hide()
end

-- Exact Tight Clink-Off-The-HUD timeline (1.42 s):
--  0.00-0.28 Tight Arc In (+110 px right / +40 px up, fade 0.08 s, +28 -> -12 deg)
--  0.28-0.42 HUD CLINK THUNK (squash 1.22x0.80, keg 1.28x0.74, nudge, flash, burst, foam, trigger card)
--  0.42-0.88 Rebound + Cheers Tip (+14 px right, 1.18x, +24 -> 0 deg)
--  0.88-1.42 Zip-Arc into Mug Pip (size -> 15 px, pop pip on landing)
local T1, T2, T3, T4 = 0.28, 0.42, 0.88, 1.42
local function Fly(targetFrame, onImpact, tier, silent)
    local R = G.TIER[tier or 1] or G.TIER[1]
    local MUGSZ = R.size
    local sqW, sqH = tier == 3 and 1.28 or 1.22, tier == 3 and 0.74 or 0.80
    fly.mug:SetTexture(ART .. R.tex)
    local tk = ScreenScale(targetFrame)
    local x1 = (targetFrame:GetRight() or 200) * tk
    local y1 = ((targetFrame:GetTop() or 400) - math.min(34, (targetFrame:GetHeight() or 100) * 0.35)) * tk
    local x0, y0 = x1 + 110, y1 + 40
    local targetPip = ActivePip()
    local px, py = PipPos(targetPip)
    for i = 1, 10 do
        drops[i] = drops[i] or fly:CreateTexture(nil, "OVERLAY")
        drops[i]:SetTexture(ART .. "foam")
        drops[i]:Hide()
    end
    fly.t = 0
    fly:SetAlpha(0)
    fly:Show()
    local impacted = false
    fly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        local x, y, w, h, deg = x1, y1, MUGSZ, MUGSZ, 0
        if t < T1 then
            local u = 1 - (1 - t / T1) ^ 2
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * u * u + 16 * math.sin(math.pi * u)
            deg = 28 - 40 * u
            self:SetAlpha(math.min(1, t / 0.08))
        elseif t < T2 then
            local u = (t - T1) / (T2 - T1)
            w = MUGSZ * (sqW + (1 - sqW) * u)
            h = MUGSZ * (sqH + (1 - sqH) * u)
            deg = -12 * (1 - u)
            if not impacted then
                impacted = true
                if not silent then Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1]) end
                -- Show/dock the card BEFORE nudging the HUD so arrive.home doesn't capture a nudged offset
                if onImpact then onImpact() end
                Nudge(targetFrame, R.nudge)
            end
        elseif t < T3 then
            local u = (t - T2) / (T3 - T2)
            x = x1 + 14 * math.sin(math.pi * math.min(1, u * 0.9))
            local peak = 1 + 0.18 * math.sin(math.pi * u)
            w, h = MUGSZ * peak, MUGSZ * peak
            deg = 24 * math.sin(math.pi * u)
        elseif t < T4 then
            local v = (t - T3) / (T4 - T3)
            local u = v < 0.5 and 2 * v * v or 1 - 2 * (1 - v) ^ 2
            px, py = PipPos(targetPip)
            x = x1 + (px - x1) * u
            y = y1 + (py - y1) * u + 26 * math.sin(math.pi * u)
            w = MUGSZ + (15 - MUGSZ) * u
            h = w
        else
            self:SetScript("OnUpdate", nil)
            self.clink:SetAlpha(0)
            for _, d in ipairs(drops) do d:Hide() end
            G.hidePip = nil
            self:Hide()
            G.CounterRefresh()
            PopPip(targetPip or ActivePip())
            return
        end
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x, y)
        self:SetSize(w, h)
        Rot(self.mug, deg)
        local c = t - T1
        if c > 0 and c < 0.34 then
            local u = c / 0.34
            self.clink:SetAlpha(1 - u)
            self.clink:SetSize(R.burst * (0.55 + 0.45 * u), R.burst * (0.55 + 0.45 * u))
            for i = 1, R.drops do
                local d = drops[i]
                local a = math.rad(200 - (i - 1) * 220 / (R.drops - 1))
                d:ClearAllPoints()
                local k = R.size / 54
                d:SetPoint("CENTER", self, "LEFT", math.cos(a) * 52 * k * u + 6, (math.sin(a) * 52 * u + 24 * u - 74 * u * u) * k)
                d:SetSize(8 * k, 8 * k)
                d:SetAlpha(1 - u)
                d:Show()
            end
        elseif c >= 0.34 and self.clink:GetAlpha() > 0 then
            self.clink:SetAlpha(0)
            for _, d in ipairs(drops) do d:Hide() end
        end
    end)
end

-- Brisk 0.78 s chain-clink mini mug off the open toast card's right edge
local C1, C2, C3 = 0.22, 0.34, 0.78
local function ChainFly(tier)
    if not (arrive and arrive:IsShown() and arrive.state == "shown" and chainFly) then return end
    local R = G.TIER[tier or 1] or G.TIER[1]
    local SZ = R.mini
    chainFly.mug:SetTexture(ART .. R.tex)
    local ak = ScreenScale(arrive)
    local x1 = (arrive:GetRight() or 220) * ak
    local y1 = ((arrive:GetTop() or 400) - (arrive:GetHeight() or 76) * 0.5) * ak
    local x0, y0 = x1 + 86, y1 + 26
    local targetPip = ActivePip()
    local px, py = PipPos(targetPip)
    for i = 1, 6 do
        chainDrops[i] = chainDrops[i] or chainFly:CreateTexture(nil, "OVERLAY")
        chainDrops[i]:SetTexture(ART .. "foam")
        chainDrops[i]:Hide()
    end
    chainFly.t = 0
    chainFly:SetAlpha(0)
    chainFly:Show()
    local clinked = false
    chainFly:SetScript("OnUpdate", function(self, el)
        if not (arrive and arrive:IsShown() and arrive.state == "shown") then
            self:Hide()
            self:SetScript("OnUpdate", nil)
            self.clink:SetAlpha(0)
            for _, d in ipairs(chainDrops) do d:Hide() end
            if arrive and arrive.float then arrive.float:Hide() end
            return
        end
        self.t = self.t + el
        local t = self.t
        local x, y, w, h, deg = x1, y1, SZ, SZ, 0
        if arrive.float and arrive.float:IsShown() then
            local fu = math.min(1, t / 0.6)
            arrive.float:ClearAllPoints()
            arrive.float:SetPoint("LEFT", arrive, "RIGHT", 6, 16 * fu)
            arrive.float:SetAlpha(1 - fu)
            if fu >= 1 then arrive.float:Hide() end
        end
        if t < C1 then
            local u = 1 - (1 - t / C1) ^ 2
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * u * u + 12 * math.sin(math.pi * u)
            deg = 24 - 36 * u
            self:SetAlpha(math.min(1, t / 0.06))
        elseif t < C2 then
            local u = (t - C1) / (C2 - C1)
            w, h = SZ * (1.20 - 0.20 * u), SZ * (0.82 + 0.18 * u)
            deg = -10 * (1 - u)
            if not clinked then
                clinked = true
                Nudge(arrive, 3)
            end
        elseif t < C3 then
            local v = (t - C2) / (C3 - C2)
            local u = v < 0.5 and 2 * v * v or 1 - 2 * (1 - v) ^ 2
            px, py = PipPos(targetPip)
            x = x1 + (px - x1) * u
            y = y1 + (py - y1) * u + 20 * math.sin(math.pi * u)
            w = SZ + (14 - SZ) * u
            h = w
        else
            self:Hide()
            self:SetScript("OnUpdate", nil)
            self.clink:SetAlpha(0)
            for _, d in ipairs(chainDrops) do d:Hide() end
            PopPip(targetPip or ActivePip())
            if arrive.float then arrive.float:Hide() end
            return
        end
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x, y)
        self:SetSize(w, h)
        Rot(self.mug, deg)
        local c = t - C1
        if c > 0 and c < 0.28 then
            local u = c / 0.28
            self.clink:SetAlpha(1 - u)
            self.clink:SetSize(56 * (0.55 + 0.45 * u), 56 * (0.55 + 0.45 * u))
            for i = 1, 6 do
                local d = chainDrops[i]
                local a = math.rad(200 - (i - 1) * 220 / 5)
                d:ClearAllPoints()
                d:SetPoint("CENTER", self, "LEFT", math.cos(a) * 38 * u + 5, math.sin(a) * 38 * u + 16 * u - 54 * u * u)
                d:SetSize(6, 6)
                d:SetAlpha(1 - u)
                d:Show()
            end
        elseif c >= 0.28 and self.clink:GetAlpha() > 0 then
            self.clink:SetAlpha(0)
            for _, d in ipairs(chainDrops) do d:Hide() end
        end
    end)
end

function G.Clink(icon, size, n)
    local f = icon:GetParent()
    if f.clinkTicker and f.clinkTicker.Cancel then f.clinkTicker:Cancel() end
    f.clink = f.clink or f:CreateTexture(nil, "OVERLAY")
    f.clink:SetTexture(ART .. "clink") f.clink:SetBlendMode("ADD")
    f.clink:SetPoint("CENTER", icon, "CENTER")
    f.clink:SetSize(size, size) f.clink:SetAlpha(1)
    local t = 0
    f.clinkTicker = C_Timer.NewTicker(0.02, function(tk)
        t = t + 0.02
        f.clink:SetAlpha(math.max(0, 1 - t / 0.3))
        f.clink:SetSize(size * (0.6 + t), size * (0.6 + t))
        if t >= 0.3 then tk:Cancel() f.clinkTicker = nil end
    end)
end

ApplyArriveText = function()
    if not arrive then return end
    arrive.line:SetText(arrive.isBack and "Cheers!" or G.Headline(arrive.reason))
    arrive.why:SetText(FormatSenders(arrive.senders, arrive.tier, arrive.isBack))
    arrive.icon:SetTexture(ART .. (G.TIER[arrive.tier or 1] or G.TIER[1]).tex)
    arrive.back:SetShown(not arrive.isBack)
    local n = #arrive.senders
    arrive.back:SetText(n > 1 and ("Raise back (" .. n .. ")") or "Raise back")
    SizeArriveCard()
    UpdateStackBadge(false)
    UpdateQueueBadge()
end

local function AddUniqueSender(list, s)
    local M = ns.Mugs
    local k = (M and M.Key and M.Key(s.name)) or tostring(s.name or ""):lower()
    for _, x in ipairs(list) do
        local xk = (M and M.Key and M.Key(x.name)) or tostring(x.name or ""):lower()
        if xk == k then
            x.tier = math.max(x.tier or 1, s.tier or 1)
            x.class = x.class or s.class
            return false
        end
    end
    list[#list + 1] = { name = s.name, class = s.class, tier = s.tier or 1 }
    return true
end

local function QueueEntry(entry)
    for _, q in ipairs(arriveQueue) do
        if (q.kind or "") == (entry.kind or "") and (q.detail or "") == (entry.detail or "")
            and (q.back and true or false) == (entry.back and true or false) then
            q.tier = math.max(q.tier or 1, entry.tier or 1)
            for _, s in ipairs(entry.senders or {}) do AddUniqueSender(q.senders, s) end
            UpdateQueueBadge()
            return
        end
    end
    if #arriveQueue < G.MAX_QUEUE then
        local senders = {}
        for _, s in ipairs(entry.senders or {}) do AddUniqueSender(senders, s) end
        arriveQueue[#arriveQueue + 1] = {
            from = senders[1] or entry.from, why = entry.why, back = entry.back and true or false,
            tier = entry.tier or 1, kind = entry.kind, detail = entry.detail,
            senders = senders,
        }
        UpdateQueueBadge()
    end
end

local function ArriveBusy()
    return arrive ~= nil and not arrive.sample
        and (arrive.state == "flying" or arrive.state == "shown" or arrive.state == "leaving")
end

local function CanMergeIntoOpen(kind, detail, back)
    if not (arrive and (arrive.state == "flying" or arrive.state == "shown") and not arrive.answered and not arrive.sample) then
        return false
    end
    return (arrive.kind or "") == (kind or "")
        and (arrive.detail or "") == (detail or "")
        and (arrive.isBack and true or false) == (back and true or false)
end

local function MergeSender(from, tier, back)
    AddUniqueSender(arrive.senders, { name = from.name, class = from.class, tier = tier or 1 })
    arrive.tier = math.max(arrive.tier or 1, tier or 1)
    arrive.from = arrive.senders[1]
    if arrive.state == "flying" then
        -- Still in the 0.28 s Fly arc: ShowCard() will render all merged senders on impact
        return
    end
    arrive.left = ARRIVE_FOR
    arrive.maxLeft = ARRIVE_FOR
    ApplyArriveText()
    UpdateStackBadge(true)
    if not back then
        local now = GetTime()
        if now - (arrive.lastSoundAt or 0) >= SOUND_GAP then
            arrive.lastSoundAt = now
            Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1])
        end
    end
    if not arrive.sample then G.Keep(from) end
    ChainFly(tier)
end

local function ShowArriveCard(entry, sample)
    if not arrive then CreateArrive() end
    CancelNudge(arrive)
    if arrive.float then arrive.float:Hide() end
    arrive.sample = sample and true or nil
    arrive.hovered = false
    arrive.answered = nil
    arrive.isBack = entry.back and true or nil
    arrive.kind, arrive.detail, arrive.reason = entry.kind, entry.detail, entry.why
    arrive.tier = entry.tier or 1
    arrive.senders = {}
    for _, s in ipairs(entry.senders or { { name = entry.from.name, class = entry.from.class, tier = entry.tier or 1 } }) do
        AddUniqueSender(arrive.senders, s)
    end
    arrive.from = arrive.senders[1]
    arrive:SetBackdropBorderColor(unpack(ARRIVE_EDGE))

    local function ShowCard()
        arrive.state = "shown"
        SyncCardWidth(arrive)
        ApplyArriveText()
        arrive:Show()
        Dock(arrive)
        G.Redock()
        Timer(arrive, arrive.isBack and 4 or ARRIVE_FOR, nil, { quiet = true, noFlash = true, glideRight = true, elastic = true, hideCount = arrive.isBack and true or false })
        if sample then
            G.hidePip = nil
            G.CounterRefresh()
        else
            for _, s in ipairs(arrive.senders) do G.Keep(s) end
        end
        if not arrive.isBack then arrive.lastSoundAt = GetTime() end
    end

    local anchor = ActiveHUD()
    if anchor then
        arrive.state = "flying"
        G.hidePip = true
        G.CounterRefresh()
        Fly(anchor, ShowCard, arrive.tier, arrive.isBack)
    else
        ShowCard()
        if not arrive.isBack then Play(ns.SOUNDS.mug[arrive.tier or 1] or ns.SOUNDS.mug[1]) end
        -- Clink off the right edge of the toast card itself when HUD is hidden
        Fly(arrive, nil, arrive.tier, true)
    end
end

ShowNextQueued = function()
    if #arriveQueue == 0 then
        UpdateQueueBadge()
        return
    end
    local nextItem = table.remove(arriveQueue, 1)
    UpdateQueueBadge()
    ShowArriveCard(nextItem, false)
end

function G.Arrive(from, reason, back, tier, kind, detail, sample)
    if not arrive then CreateArrive() end
    if not sample and CanMergeIntoOpen(kind, detail, back) then
        MergeSender(from, tier, back)
        return
    end
    if not sample and ArriveBusy() then
        QueueEntry({
            from = from, why = reason, back = back and true or false,
            tier = tier or 1, kind = kind, detail = detail,
            senders = { { name = from.name, class = from.class, tier = tier or 1 } },
        })
        return
    end
    ShowArriveCard({
        from = from, why = reason, back = back and true or false,
        tier = tier or 1, kind = kind, detail = detail,
        senders = { { name = from.name, class = from.class, tier = tier or 1 } },
    }, sample)
end

function G.ArriveBatch(batch)
    if not batch or not batch.entries or #batch.entries == 0 then return end
    if not arrive then CreateArrive() end
    local first = batch.entries[1]
    if CanMergeIntoOpen(batch.kind, batch.detail, batch.back) then
        for _, e in ipairs(batch.entries) do MergeSender(e.from, e.tier, batch.back) end
        return
    end
    local senders = {}
    for _, e in ipairs(batch.entries) do
        AddUniqueSender(senders, { name = e.from.name, class = e.from.class, tier = e.tier or 1 })
    end
    local entry = {
        from = senders[1] or first.from, why = batch.why or first.why, back = batch.back and true or false,
        tier = batch.tier or first.tier or 1, kind = batch.kind, detail = batch.detail,
        senders = senders,
    }
    if ArriveBusy() then
        QueueEntry(entry)
        return
    end
    ShowArriveCard(entry, false)
end

function G.Keep(who, count)
    G.raised = Campaign()
    if count ~= false and who and who.name and who.name ~= "" then
        local r = G.raised[who.name] or { class = who.class, n = 0 }
        r.n, r.class = r.n + 1, who.class or r.class
        G.raised[who.name] = r
    end
    if not (fly and fly:IsShown()) then G.hidePip = nil end
    G.CounterRefresh()
end

function G.Restore()
    G.raised = Campaign()
    if ns.Mugs and ns.Mugs.Total() > 0 then G.Keep({ name = "" }, false) end
end
ns.OnBind(function()
    if not (ns.myName or ns.myFull) then return end
    if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(G.Restore) end) end
end)

function G.Redock()
    for _, f in ipairs({ offer or false, arrive or false }) do
        if f and f:IsShown() and f.phase ~= "out" and (ActiveHUD() or S.hud) and not f.dragging then
            SyncCardWidth(f)
            Dock(f)
            f.home = { f:GetPoint() }
        end
    end
end

-- Received-only counting: sending records p.g (for mugsup ladder & log) only
-- when M.Send succeeds, and never bumps db.campaign.mugs or the HUD pip counter.
function G.Raise(who, why, back, tier, kind, detail, typed)
    if not who then return false end
    local M = ns.Mugs
    if not typed and M then M.Emote(who) end
    local ok = false
    if M then
        ok = M.Send(who, kind or "toast", detail or "", back, tier) and true or false
        if ok then M.Record(who, kind or "toast", "gave") end
    end
    G.CounterRefresh()
    return ok
end
