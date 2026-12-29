-- Warpath: Gesture
-- 3.10 / 3.10.4: raise a mug to a companion — Tight Clink-Off-The-HUD (1.90 s),
-- Twin-Mug Cheers Clink on "Cheers!" replies (2.24 s), Two-Mug Cheers Clink on
-- Raise back (2.58 s: slow-mo wind-up, hitstop rim clink, their mug zips to
-- the Mug Pip while yours coils in slow-mo and accelerates out), clean Send-Out
-- launch on initiate (1.56 s: slow-mo pull-back hold + accelerating release),
-- multi-mug burst coalescing with chain-clinks (1.10 s), display queue,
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
local OFFER_FOR, ARRIVE_FOR, CHEERS_FOR = 30, 30, 4
local GREY = { 0.63, 0.63, 0.63 }
local OFFER_EDGE = { 0.78, 0.64, 0.28, 0.85 }
local ARRIVE_EDGE = { 1.00, 0.82, 0.00, 0.90 }
local AMBER_FLASH = { 1.00, 0.78, 0.22, 1.00 }
local SOUND_GAP = 2.0
G.MAX_QUEUE = 10
G.TIP_ROWS = 5

-- Sounds (layered Master clinks for clear loudness; keg is a file id behind cfg.sound).
ns.SOUNDS = ns.SOUNDS or {}
ns.SOUNDS.mug = {
    offer = { "PUT_DOWN_GEMS", 1204 },
    { "PICK_UP_GEMS", 1221, layers = 2, extra = { "PUT_DOWN_GEMS", 1204 } },              -- one mug lands
    { "PUT_DOWN_GEMS", 1204, layers = 2, extra = { "PICK_UP_GEMS", 1221, layers = 2 } },  -- two mugs
    { file = 567567, layers = 2, extra = { "PUT_DOWN_GEMS", 1204 } },                     -- a keg
}
local function PlayOne(s)
    if not s then return end
    local n = s.layers or 1
    if s.file then
        if PlaySoundFile then
            for _ = 1, n do pcall(PlaySoundFile, s.file, "Master") end
        end
    else
        local id = (SOUNDKIT and SOUNDKIT[s[1]]) or s[2]
        if id and PlaySound then
            for _ = 1, n do pcall(PlaySound, id, "Master", false) end
        end
    end
end
local function Play(s)
    if not (s and ns.cfg and ns.cfg.sound) then return end
    PlayOne(s)
    if s.extra then PlayOne(s.extra) end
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
    -- the card's own OnLeave runs as the mouse reaches a button on it
    b:HookScript("OnEnter", function() f.hovered = true end)
    b:HookScript("OnLeave", function() f.hovered = false end)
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

local function DockCard(f)
    local Bx = ns.Boxes
    if Bx and Bx.Place(f) then return end
    local anchor = ActiveHUD()
    -- no panel up: under the mug counter while it shows (unless you hung the
    -- counter from another box), else where the war table would be
    local strip = not anchor and G.Strip and G.Strip()
    local spot = strip and Bx and Bx.Spot(strip)
    if spot and spot.to then strip = nil end
    local ref = anchor or strip or S.hud
    if not ref then return end
    local function K(x) return Bx and Bx.K(x) or 1 end
    local function Edge(x, v) return v and v * K(x) end
    local low, lowB = ref, Edge(ref, (anchor or strip) and ref:GetBottom() or ref:GetTop())
    for _, n in ipairs({ "WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer" }) do
        local b = _G[n]
        if b and b ~= f and b:IsShown() and b.phase ~= "out" and not (f:GetName() == "WarpathMugOffer" and n == "WarpathMugOffer")
            and not (Bx and not Bx.Joined(b)) then
            local bot = Edge(b, b:GetBottom())
            if bot and (not lowB or bot < lowB) then low, lowB = b, bot end
        end
    end
    local k = K(f)
    f:ClearAllPoints()
    if low == ref and not anchor and not strip then
        f:SetPoint("TOPLEFT", ref, "TOPLEFT", 0, 0)
    elseif lowB and lowB < f:GetHeight() * k + 6 then
        f:SetPoint("BOTTOMLEFT", ref, "TOPLEFT", 0, 3 / k)
    else
        f:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, -3 / k)
    end
end

-- Who Rolled What isn't in the column, so it can be where the card goes
-- (docked, or at a place of your own): the card gives way.
local function Dock(f)
    DockCard(f)
    if ns.Boxes then ns.Boxes.GiveWay(f, _G.WarpathRollsHUD, ActiveHUD()) end
end

local IN_T, OUT_T, GLIDE_DX = 0.28, 0.26, 28
local function Place(f, dx)
    if not f.home then return end
    local p, rel, rp, x, y = unpack(f.home)
    f:ClearAllPoints()
    f:SetPoint(p, rel, rp, (x or 0) + dx, y or 0)
end

local UNHOOK = { "WarpathMugOffer", "WarpathMugArrive", "WarpathAllyAsk", "WarpathMugCounter", "WarpathSightings" }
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
local CELEB_T, CELEB_OUT_T = 0.26, 0.20
local function Leave(f)
    if f.phase == "out" then return end
    CancelNudge(f)
    if f.float then f.float:Hide() end
    if f == G.arrive then f.state = "leaving" end
    f.outDur = nil
    f.phase, f.pt = "out", 0
    Unhook(f)
end

local function CelebrateLeave(f, label)
    if f.phase == "out" or f.phase == "celeb" then return end
    CancelNudge(f)
    if f.float then f.float:Hide() end
    if f == G.arrive then f.state = "leaving" end
    Place(f, 0)
    f:SetAlpha(1)
    if f.line then f.line:SetText("Cheers!") end
    if f.why and label then f.why:SetText(label) end
    if f.back then f.back:Hide() end
    if f.icon then f.icon:Hide() end
    if f.stackBadge then f.stackBadge:Hide() end
    if f.count then f.count:SetText("") end
    if f.SetBackdropBorderColor then f:SetBackdropBorderColor(unpack(AMBER_FLASH)) end
    f.outDur = CELEB_OUT_T
    f.phase, f.pt = "celeb", 0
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
            local settle = opts.elastic and (7 * math.sin(math.pi * u) * (1 - u)) or 0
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
        elseif self.phase == "celeb" then
            if self.pt >= CELEB_T then
                CancelNudge(self)
                self.phase, self.pt = "out", 0
                Unhook(self)
            end
        else -- out
            local u = math.min(1, self.pt / (self.outDur or OUT_T))
            Place(self, -18 * u * u)
            self:SetAlpha(1 - u)
            if u >= 1 then
                Place(self, 0)
                self.phase, self.outDur = nil, nil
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
local SendOut -- forward declaration (used by CreateOffer and G.Raise)
local offer
-- The card has three faces (Joe, Dec 21): one person's moment (as since 3.10);
-- one moment shared by several, with one button; and, for different moments,
-- a list with a button a row, big ones on top, that scrolls past VIEW_H.
-- offer.rows holds what's on it: { kind, detail, tier, people = { who }, done }.
local ROW_ICON, ROW_TX, ROW_BTN, VIEW_H, HEAD_Y = 22, 28, 50, 152, 28
local RAISE_WORDS = { "Raise a mug", "Raise two mugs", "Roll out a keg" }

local function Left()   -- mugs still to answer
    local n = 0
    for _, r in ipairs(offer.rows or {}) do if not r.done then n = n + #r.people end end
    return n
end

-- the time to read a card: longer for a longer list
local function OfferTime() return math.min(60, OFFER_FOR + 5 * math.max(0, #(offer.rows or {}) - 1)) end

-- Raise a mug to everyone on a row; the emote and the flying mug play once.
local function RaiseRow(r, quiet, origin)
    if r.done then return quiet end
    r.done = true
    if ns.Mugs then ns.Mugs.SendRound(r.people, r.kind, r.detail, r.tier) end
    for _, who in ipairs(r.people) do
        G.Count(r.kind, "raised")
        G.Raise(who, r.why, nil, r.tier, r.kind, r.detail, quiet, not quiet and origin or false)
        quiet = true
    end
    return quiet
end

local function Settle(what)   -- the rest is declined or timed out
    local M = ns.Mugs
    for _, r in ipairs(offer.rows or {}) do
        if not r.done then
            r.done = true
            for _ in ipairs(r.people) do
                -- a Not now to a whole list isn't three to one kind of moment
                if #offer.rows == 1 and _ == 1 then G.Count(r.kind, what) elseif M then M.Count(r.kind, what) end
            end
        end
    end
end

local function CreateOffer()
    offer = Block("WarpathMugOffer", OFFER_H, OFFER_EDGE)
    G.offer = offer
    offer.line = offer.Text("GameFontNormal", -9)
    do local font, _, flags = GameFontNormal:GetFont() offer.line:SetFont(font, 14, flags) end
    offer.line:SetWordWrap(true)
    offer.raise = Button(offer, "Raise a mug", 112, "BOTTOMLEFT", 10)
    offer.countS = " s"
    offer.raise:SetScript("OnClick", function()
        if offer.answered then return end
        offer.answered = true
        if offer.sample then
            if SendOut then SendOut(offer.raise, offer.tier) end
            Leave(offer)
            if ns.Tour and ns.Tour.OnSampleAction then ns.Tour.OnSampleAction("mugoffer", "raised") end
            return
        end
        local quiet = false
        for _, r in ipairs(offer.rows) do quiet = RaiseRow(r, quiet, offer.raise) end
        Leave(offer)
    end)
    offer.no = Button(offer, "Not now", 74, "BOTTOMRIGHT", -10)
    offer.no:SetScript("OnClick", function()
        if offer.answered then return end
        offer.answered = true
        if offer.sample then
            Leave(offer)
            if ns.Tour and ns.Tour.OnSampleAction then ns.Tour.OnSampleAction("mugoffer", "declined") end
            return
        end
        Settle("declined")
        Leave(offer)
    end)
    -- the list
    offer.head = offer:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    offer.head:SetPoint("TOPLEFT", 10, -9)
    offer.view = CreateFrame("Frame", nil, offer)
    offer.view:SetPoint("TOPLEFT", 8, -HEAD_Y)
    if offer.view.SetClipsChildren then offer.view:SetClipsChildren(true) end
    offer.track = offer.view:CreateTexture(nil, "OVERLAY")
    offer.track:SetColorTexture(1, 0.82, 0, 0.12)
    offer.track:SetPoint("TOPRIGHT", 0, 0)
    offer.track:SetPoint("BOTTOMRIGHT", 0, 0)
    offer.track:SetWidth(3)
    offer.thumb = offer.view:CreateTexture(nil, "OVERLAY")
    offer.thumb:SetColorTexture(1, 0.82, 0, 0.65)
    offer.thumb:SetWidth(3)
    offer.pool, offer.off, offer.maxOff = {}, 0, 0
    offer:SetScript("OnMouseWheel", function(_, delta)
        if offer.maxOff <= 0 then return end
        offer.off = math.max(0, math.min(offer.maxOff, offer.off - delta * 24))
        G.OfferScroll()
    end)
    offer:EnableMouse(true)
    offer:SetScript("OnEnter", function(self)
        self.hovered = true
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local rows = not self.sample and self.rows or {}
        if #rows > 1 or (rows[1] and #rows[1].people > 1) then
            GameTooltip:AddLine("Raise a mug to", 1, 0.82, 0)
            local n = 0
            for _, r in ipairs(rows) do
                for _, who in ipairs(r.people) do
                    n = n + 1
                    if n <= 12 then GameTooltip:AddLine(Inked(who.name, who.class)) end
                end
            end
            if n > 12 then GameTooltip:AddLine(("and %d more"):format(n - 12), 0.63, 0.63, 0.63) end
            GameTooltip:AddLine("A mug lands on each one's screen.", 1, 1, 1, true)
        else
            GameTooltip:AddLine("Raise a mug to " .. (self.who and self.who.name or "?"), 1, 0.82, 0)
            GameTooltip:AddLine(G.EmoteWords() .. ", and a mug lands on their screen.", 1, 1, 1, true)
        end
        GameTooltip:AddLine("Paused while hovering · expires in " .. (self.maxLeft or OFFER_FOR) .. " s.", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    offer:SetScript("OnLeave", function(self)
        self.hovered = false
        GameTooltip_Hide()
    end)
end

-- "Mira, Tolven and 3 more", each name in its class colour
local function NameList(people, max)
    local out = {}
    for i = 1, math.min(#people, #people > max and max or #people) do
        out[i] = people[i].you and "you" or Inked(FirstName(people[i].name), people[i].class)
    end
    if #people > max then return table.concat(out, ", ") .. (" and %d more"):format(#people - max) end
    if #out == 1 then return out[1] end
    return table.concat(out, ", ", 1, #out - 1) .. " and " .. out[#out]
end

-- The moment's words around the name: before and after it, for one or several
local MARK = "\1"
local function Around(r)
    local line = r.kind and select(2, ns.Mugs.Words(r.kind, r.detail, MARK, r.people[1].class))
    if not line then   -- no moment behind it: the words as they were given
        local why, first = r.why or "", FirstName(r.people[1].name)
        local a, b = why:find(first, 1, true)
        line = a and (why:sub(1, a - 1) .. MARK .. why:sub(b + 1)) or why
    end
    local at = line:find(MARK, 1, true)
    if not at then return line, "" end
    local pre, post = line:sub(1, at - 1), line:sub(at + 1)
    if #r.people > 1 then
        post = post:gsub("^ is ", " are "):gsub("^ has ", " have "):gsub("^ wears ", " wear ")
            :gsub(" a first ", " their first "):gsub(" an old ", " old ")
    end
    return pre, post
end

-- A row's second line: the same words without the name ("cleared Hyjal
-- Summit", "Good run: no deaths")
local function RowWords(r)
    local pre, post = Around(r)
    pre = pre:gsub("[%s,]+$", "")
    pre = pre:gsub("%s+with$", ""):gsub("%s+for$", ""):gsub("%s+beside$", " beside you")
    if pre == "" then post = post:gsub("^'s%s+", ""):gsub("^[%s:,%.]+", "") else post = post:gsub("^'s%s+", " ") end
    local words = (pre .. post):gsub("!$", ""):gsub("^%s+", "")
    return words
end

-- group the moments: people who share one share a row
local function AddRows(rows, list)
    local M = ns.Mugs
    for _, c in ipairs(list) do
        local hit
        for _, r in ipairs(rows) do
            if not r.done and r.kind == c.kind and r.detail == (c.detail or "")
                and (c.kind ~= "class" or r.people[1].class == c.who.class) then hit = r break end
        end
        if hit then
            local had = false
            for _, p in ipairs(hit.people) do if M.Key(p.name) == M.Key(c.who.name) then had = true end end
            if not had then hit.people[#hit.people + 1] = c.who end
        else
            local r = { kind = c.kind, detail = c.detail or "", tier = c.tier or 1, why = c.line, t = c.t or time(), people = { c.who } }
            local at = #rows + 1   -- after the others of its size
            for i, x in ipairs(rows) do if (x.tier or 1) < r.tier then at = i break end end
            table.insert(rows, at, r)
        end
    end
end

function G.OfferScroll()
    for _, b in ipairs(offer.pool) do
        if b:IsShown() then
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", 0, -(b.y - offer.off))
            b:SetPoint("TOPRIGHT", offer.maxOff > 0 and -6 or 0, -(b.y - offer.off))
        end
    end
    local over = offer.maxOff > 0
    offer.track:SetShown(over)
    offer.thumb:SetShown(over)
    if over then
        local h = offer.viewH
        local th = math.max(18, math.floor(h * h / (h + offer.maxOff) + 0.5))
        offer.thumb:SetHeight(th)
        offer.thumb:ClearAllPoints()
        offer.thumb:SetPoint("TOPRIGHT", offer.view, "TOPRIGHT", 0, -math.floor((h - th) * offer.off / offer.maxOff + 0.5))
    end
end

local DrawOffer
local function RowFrame(i)
    local b = offer.pool[i]
    if b then return b end
    b = CreateFrame("Frame", nil, offer.view)
    b.rule = b:CreateTexture(nil, "ARTWORK")
    b.rule:SetColorTexture(OFFER_EDGE[1], OFFER_EDGE[2], OFFER_EDGE[3], 0.22)
    b.rule:SetHeight(1)
    b.rule:SetPoint("TOPLEFT", 0, 0)
    b.rule:SetPoint("TOPRIGHT", 0, 0)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ROW_ICON, ROW_ICON)
    b.icon:SetPoint("TOPLEFT", 1, -4)
    b.name = b:CreateFontString(nil, "ARTWORK", "GameFontNormalSmall")
    b.name:SetPoint("TOPLEFT", ROW_TX, -4)
    b.name:SetJustifyH("LEFT")
    b.name:SetWordWrap(false)
    b.what = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.what:SetPoint("TOPLEFT", ROW_TX, -4 - SMALL_LINE)
    b.what:SetJustifyH("LEFT")
    b.what:SetWordWrap(true)
    b.done = b:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    b.done:SetPoint("TOPRIGHT", -6, -9)
    b.done:SetText("raised")
    b.done:SetTextColor(0.56, 0.82, 0.42)
    b.raise = CreateFrame("Button", nil, b, "UIPanelButtonTemplate")
    b.raise:SetSize(ROW_BTN, 18)
    b.raise:SetPoint("TOPRIGHT", 0, -6)
    if b.raise.SetNormalFontObject then
        b.raise:SetNormalFontObject("GameFontNormalSmall")
        b.raise:SetHighlightFontObject("GameFontHighlightSmall")
    end
    b.raise:SetScript("OnEnter", function() offer.hovered = true end)
    b.raise:SetScript("OnLeave", function() offer.hovered = false end)
    b.raise:SetScript("OnClick", function()
        local r = b.row
        if offer.answered or not r or r.done then return end
        RaiseRow(r, false, b.raise)
        if Left() == 0 then
            offer.answered = true
            Leave(offer)
            return
        end
        DrawOffer()
        offer.maxLeft = OfferTime()
        offer.left = offer.maxLeft
    end)
    offer.pool[i] = b
    return b
end

-- Draw offer.rows on the card and size it. The width is the HUD's.
DrawOffer = function()
    local rows = offer.rows
    local n, w = Left(), SyncCardWidth(offer)
    local list = #rows > 1
    offer.icon:SetShown(not list)
    offer.line:SetShown(not list)
    offer.head:SetShown(list)
    offer.view:SetShown(list)
    offer.count:ClearAllPoints()
    if not list then
        local r = rows[1]
        offer.off, offer.maxOff = 0, 0
        offer:EnableMouseWheel(false)
        offer.count:SetPoint("TOP", offer.icon, "BOTTOM", 0, -1)
        offer.icon:SetTexture(ART .. (G.TIER[r.tier or 1] or G.TIER[1]).tex)
        local pre, post = Around(r)
        offer.line:SetText(pre .. NameList(r.people, 4) .. post)
        offer.raise:SetText(#r.people > 2 and ("Raise to all " .. #r.people) or #r.people == 2 and "Raise to both"
            or RAISE_WORDS[r.tier or 1] or RAISE_WORDS[1])
        offer:SetHeight(math.max(OFFER_H, 9 + Lines(offer.line) * LINE + 8 + 29))
        return
    end
    offer.count:SetPoint("TOPRIGHT", -10, -10)
    offer.head:SetText(n == 1 and "1 mug to raise" or n .. " mugs to raise")
    offer.raise:SetText(n == 1 and "Raise it" or n == 2 and "Raise both" or "Raise all " .. n)
    local y, inner = 0, w - 16
    for i, r in ipairs(rows) do
        local b = RowFrame(i)
        b.row, b.y = r, y
        b.icon:SetTexture(ART .. (G.TIER[r.tier or 1] or G.TIER[1]).tex)
        local tw = inner - 6 - ROW_TX - ROW_BTN - 4
        b.name:SetWidth(tw)
        b.what:SetWidth(tw)
        b.name:SetText(#r.people > 2 and NameList(r.people, 1) or NameList(r.people, 2))
        b.what:SetText(RowWords(r))
        b.raise:SetText(#r.people > 1 and "Raise " .. #r.people or "Raise")
        b.raise:SetShown(not r.done)
        b.done:SetShown(r.done and true or false)
        for _, o in ipairs({ b.icon, b.name, b.what }) do o:SetAlpha(r.done and 0.45 or 1) end
        local h = b.what:GetStringHeight() or 0
        b:SetHeight(math.max(32, 4 + SMALL_LINE + math.max(SMALL_LINE, math.ceil(h)) + 4))
        b:Show()
        y = y + b:GetHeight()
    end
    for i = #rows + 1, #offer.pool do offer.pool[i]:Hide() end
    offer.viewH = math.min(VIEW_H, y)
    offer.maxOff = math.max(0, y - offer.viewH)
    offer.off = math.max(0, math.min(offer.maxOff, offer.off))
    offer.view:SetSize(inner, offer.viewH)
    offer:EnableMouseWheel(offer.maxOff > 0)
    G.OfferScroll()
    offer:SetHeight(HEAD_Y + offer.viewH + 6 + 29)
end

local function TimedOut()
    if offer.sample then return end
    if ns.Mugs and ns.Mugs.InCombat() then ns.Mugs.Requeue(offer.rows) end   -- no time to answer in a fight
    Settle("timed out")
end

-- Who's on the card that's up and waiting for an answer: { [key] = true }
function G.OfferOpen()
    if not (offer and offer:IsShown() and offer.rows and not offer.answered and not offer.sample
        and (offer.phase == "in" or offer.phase == "wait")) then return nil end
    local on = {}
    for _, r in ipairs(offer.rows) do for _, who in ipairs(r.people) do on[ns.Mugs.Key(who.name)] = true end end
    return on
end

-- list: { kind, who, detail, tier, line } (Mugs.lua, biggest first). join:
-- added to the card that's up, which starts its time again.
function G.OfferMany(list, join)
    if (InCombatLockdown and InCombatLockdown()) or not (ActiveHUD() or S.hud) then return false end
    if join and not G.OfferOpen() then join = false end
    if not offer then CreateOffer() end
    if not join then
        CancelNudge(offer)
        offer.sample, offer.answered, offer.hovered = nil, nil, false
        offer.rows, offer.off = {}, 0
        offer:SetBackdropBorderColor(unpack(OFFER_EDGE))
    end
    AddRows(offer.rows, list)
    for _, c in ipairs(list) do G.Count(c.kind, "offered") end
    local r = offer.rows[1]
    offer.who, offer.why, offer.tier, offer.kind, offer.detail = r.people[1], r.why, r.tier, r.kind, r.detail
    DrawOffer()
    offer:Show()
    if join then
        Place(offer, 0)
        Dock(offer)
        offer.home = { offer:GetPoint() }
        offer.maxLeft = OfferTime()
        offer.left = offer.maxLeft
    else
        Dock(offer)
        Timer(offer, OfferTime(), TimedOut, { quiet = true })
    end
    G.Redock()
    return true
end

-- Take off the card what Mine(c) says yes to (c: kind, detail, tier, who). The last
-- one takes the card with it.
function G.Withdraw(Mine)
    if not G.OfferOpen() then return end
    local cut = false
    for i = #offer.rows, 1, -1 do
        local r = offer.rows[i]
        for j = #r.people, 1, -1 do
            if not r.done and Mine({ kind = r.kind, detail = r.detail, tier = r.tier, who = r.people[j] }) then
                table.remove(r.people, j)
                cut = true
            end
        end
        if #r.people == 0 then table.remove(offer.rows, i) end
    end
    if not cut then return end
    if Left() == 0 then
        offer.answered = true
        Leave(offer)
        return
    end
    local r = offer.rows[1]
    offer.who, offer.why, offer.tier, offer.kind, offer.detail = r.people[1], r.why, r.tier, r.kind, r.detail
    DrawOffer()
    G.Redock()
end

-- One moment, or the tour's sample (its words are the tour's own)
function G.Offer(who, why, tier, kind, detail, sample)
    if not sample then return G.OfferMany({ { who = who, line = why, tier = tier, kind = kind, detail = detail } }) end
    if (InCombatLockdown and InCombatLockdown()) or not (ActiveHUD() or S.hud) then return false end
    if not offer then CreateOffer() end
    CancelNudge(offer)
    offer.sample, offer.answered, offer.hovered = true, nil, false
    offer.who, offer.why, offer.tier, offer.kind, offer.detail = who, why, tier, kind, detail
    offer.rows = { { kind = "toast", detail = "", tier = tier or 1, why = why, people = { who } } }
    offer:SetBackdropBorderColor(unpack(OFFER_EDGE))
    DrawOffer()
    local first = FirstName(who.name)
    local at, to = why:find(first, 1, true)
    offer.line:SetText(at and (why:sub(1, at - 1) .. Inked(first, who.class) .. why:sub(to + 1)) or why)
    offer:SetHeight(math.max(OFFER_H, 9 + Lines(offer.line) * LINE + 8 + 29))
    offer:Show()
    Dock(offer)
    Timer(offer, OFFER_FOR, TimedOut, { quiet = true })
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

-- How big a mug is as it lands: the counter's own icon.
local function LandSize(p, size)
    return p and p.mugSize and p.mugSize * ScreenScale(p) or size
end

local function PopPip(p)
    if not p then return end
    local size = p.mugSize or 16
    p.popT = 0
    if p.t and p.t.SetVertexColor then p.t:SetVertexColor(1, 0.90, 0.35) end
    p:SetScript("OnUpdate", function(self, el)
        self.popT = (self.popT or 0) + el
        local u = math.min(1, self.popT / 0.34)
        local sc = 1 + 0.42 * math.sin(math.pi * u) * (1 - 0.28 * u)
        if self.t then self.t:SetSize(size * sc, size * sc) end
        if u >= 1 then
            if self.t then
                self.t:SetSize(size, size)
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
    local strip = not hud and G.Strip()
    if strip then return strip end
    if G.pip then return G.pip end
end

local function PipPos(targetPip)
    local p = targetPip or ActivePip()
    if p and p:IsShown() then
        local l, t, b = p:GetLeft(), p:GetTop(), p:GetBottom()
        local k = ScreenScale(p)
        if l and t and b then return (l + (p.mugX or 8)) * k, ((t + b) / 2) * k end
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
        if G.Owes(tgt.name) then
            GameTooltip:AddLine("Click to raise one back to " .. FirstName(tgt.name), 1, 0.82, 0)
        elseif ok then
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
    G.raised = Campaign()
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

-- A click on a mug counter: a mug to the companion you're targeting. While
-- theirs to you is unanswered it's the mug back, never a new round (Joe, Dec 28).
function G.Toast(from)
    local who = TargetCompanion()
    local M = ns.Mugs
    if not (who and M) then return end
    if G.AnswerArrival(who.name) then
        M.HoldManual(who.name)   -- a second click isn't a new round either
        G.CounterRefresh()
        return
    end
    local ok, left = M.CanSendManual(who.name)
    if not ok then
        if ns.Print then ns.Print(("You just raised a mug to %s. Wait %ds."):format(FirstName(who.name), left)) end
        return
    end
    G.Raise(who, nil, false, 1, "toast", "", false, from)
    G.CounterRefresh()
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
    p:SetScript("OnClick", function() G.Toast(p) end)
    p:SetScript("OnMouseWheel", function(_, d)
        if ns.Boxes and ns.Boxes.Wheel then ns.Boxes.Wheel(hud, d) end
    end)
    p:SetScript("OnEnter", function(self)
        if ns.Boxes and ns.Boxes.Hover then ns.Boxes.Hover(hud) end
        if TargetCompanion() and self.ring then self.ring:Show() end
        if hud == S.hud and ns.Tour and ns.Tour.OnInteract then ns.Tour.OnInteract("mugs") end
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
-- Floating counter strip, while no panel is up. 3.10.6 (Joe, 2026-12-22):
-- with "Keep it small" (cfg.mugStay) it stays, and a click raises a mug to
-- your target. Otherwise it slides in when a mug arrives, the mug lands in it
-- and the number goes up, and it leaves LINGER s after the card.
---------------------------------------------------------------------------
G.LINGER = 3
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
    counter.DefaultBorder = function(self) self:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
    counter.mugX, counter.mugSize = 24, 28   -- where a flying mug lands, and how big
    counter:EnableMouse(true)
    counter:SetScript("OnMouseUp", function(self, button)
        if self.dragging or (ns.Boxes and ns.Boxes.JustDropped(self)) then return end
        if button == "RightButton" then
            GameTooltip_Hide()
            G.CounterMenu(self)
        elseif button == "LeftButton" then
            G.Toast(self)
        end
    end)
    counter:SetScript("OnEnter", function(self) G.CounterTip(self) end)
    counter:SetScript("OnLeave", GameTooltip_Hide)
    counter:Hide()
    G.counter = counter
    if ns.Boxes then ns.Boxes.Register(counter, { solo = true }) end
    return counter
end

-- The strip, while it's up (not on its way out).
function G.Strip()
    return counter and counter:IsShown() and counter.phase ~= "out" and counter or nil
end

function G.CounterMenu(owner)
    if not (ns.Boxes and ns.Boxes.HUDMenu) then return end
    local cfg = ns.cfg
    ns.Boxes.HUDMenu(owner, {
        label = "Mug counter",
        openChronicle = function() if ns.Chronicle then ns.Chronicle.Open() end end,
        onHide = cfg and cfg.mugStay and function()
            cfg.mugStay = false
            if counter then ns.Boxes.Slide(counter, false) end
            ns.Print("mug counter hidden. It still comes up when a mug arrives. |cffffd100/warpath screen|r brings it back.")
        end or nil,
    })
end

local lingers = 0   -- counts up: only the newest wait may close the strip
local function LeaveStrip(c)
    if c.leaving then return end
    lingers = lingers + 1
    local mine = lingers
    c.leaving = true
    C_Timer.After(G.LINGER, function()
        if mine ~= lingers or not c.leaving then return end
        c.leaving = nil
        if ns.Boxes then ns.Boxes.Slide(c, false) else c:Hide() end
    end)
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
    local stay = ns.cfg and ns.cfg.mugStay and S.hud and S.ready
    local want = not anchor and (stay or G.landing or (G.arrive and G.arrive:IsShown())) and true or false
    if not want then
        if counter and counter:IsShown() and counter.phase ~= "out" then
            if anchor or (ns.cfg and ns.cfg.hudShown) then   -- a panel's own counter takes over
                counter.leaving = nil
                if ns.Boxes then ns.Boxes.Unslide(counter, false) else counter:Hide() end
            else
                LeaveStrip(counter)
            end
        end
        if not counter and total <= 0 then return end
    end
    local c = counter or CreateCounter()
    if want then c.leaving = nil end
    total = math.max(0, total - (G.landing or 0))   -- the mug in the air isn't in yet
    c.n:SetText(total == 0 and "No mugs yet" or total == 1 and "1 mug" or (total .. " mugs"))
    local mates = Mates()
    local top = mates[1]
    local first = top and FirstName(top.name)
    c.top:SetText(first and ("\194\183  " .. (#mates > 1 and "top: " or "with ") .. Inked(first, top.class)) or "")
    local room = G.COUNTER_W - 10 - 28 - 8 - (c.n:GetStringWidth() or 0) - 8 - 12
    c.top:SetWidth(math.max(1, room))
    if (c.top:GetStringWidth() or 0) > room then c.top:SetText("") end
    if c.phase ~= "out" or want then
        if S.hud and not c.dragging and not (ns.Boxes and ns.Boxes.Place(c)) then
            c:ClearAllPoints()
            c:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 3 / (ns.Boxes and ns.Boxes.K(c) or 1))
        end
        if ns.Boxes and c.slide then ns.Boxes.Placed(c) end
    end
    if want then
        if not ns.Boxes then c:Show() elseif not (c.slide and c.slide.dir == "in") then ns.Boxes.Slide(c, true) end
    end
    if c.t.SetVertexColor and not c:GetScript("OnUpdate") then
        if okTgt then c.t:SetVertexColor(1, 0.88, 0.25) else c.t:SetVertexColor(1, 1, 1) end
    end
    c.t:SetShown(not G.hidePip)
end

-- Listen for target changes so the Mug Pip lights up immediately
do
    local tev = CreateFrame("Frame")
    tev:RegisterEvent("PLAYER_TARGET_CHANGED")
    tev:SetScript("OnEvent", function()
        if next(pips) or counter then pcall(G.CounterRefresh) end
    end)
end

---------------------------------------------------------------------------
-- Coalescing Arrivals, Display Queue, Tight Clink-Off-The-HUD & Chain Clinks
---------------------------------------------------------------------------
local arrive, fly, chainFly, backFly, sendFly
local arriveQueue = {}
G.arriveQueue = arriveQueue
local drops, chainDrops, backDrops, backFans, sendPuffs = {}, {}, {}, {}, {}

G.TIER = {
    { tex = "mug",  size = 86,  mini = 68, burst = 116, drops = 6,  nudge = 3.0 },
    { tex = "mug2", size = 96,  mini = 75, burst = 136, drops = 8,  nudge = 3.5 },
    { tex = "keg",  size = 108, mini = 82, burst = 156, drops = 10, nudge = 4.5 },
}

local function Rot(tex, deg)
    if tex and tex.SetRotation then tex:SetRotation(math.rad(deg)) end
end

local function Mirror(tex, flip)
    if not (tex and tex.SetTexCoord) then return end
    if flip then tex:SetTexCoord(1, 0, 0, 1) else tex:SetTexCoord(0, 1, 0, 1) end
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

local ApplyArriveText, BackClink, QueueEntry -- forward declarations
-- One round for the group: the others in it get your Cheers too.
local function JoinRest(senders, why, tier, kind, detail)
    local n = 0
    if not (ns.Mugs and ns.Mugs.BigRound(kind, detail, tier)) then return n end
    for _, w in ipairs(ns.Mugs and ns.Mugs.RoundMates(kind, detail, senders, tier) or {}) do
        G.Raise(w, why, true, tier, kind, detail, true)
        n = n + 1
    end
    return n
end
-- A mug of theirs you haven't answered that isn't on a card yet: flying in,
-- behind another card, or waiting out a fight. Their name's place in senders,
-- and the queued entry (nil: the one flying in).
local function Unseen(name)
    local M = ns.Mugs
    local want = M.Key(M.ResolveName and M.ResolveName(name) or name)
    local function Find(list)
        for i, s in ipairs(list or {}) do if M.Key(s.name) == want then return i end end
    end
    if arrive and arrive.state == "flying" and not (arrive.isBack or arrive.answered or arrive.sample) then
        local i = Find(arrive.senders)
        if i then return i end
    end
    for n, q in ipairs(arriveQueue) do
        local i = not q.back and Find(q.senders)
        if i then return i, q, n end
    end
end
-- Raised back before it showed: it still comes, as "Cheers!" with no button.
local function AnswerUnseen(name, typed)
    local M = ns.Mugs
    if not (name and M) then return false end
    local i, q, n = Unseen(name)
    if not i then
        local a = M.AnswerWaiting(name)
        if a then
            G.Raise(a.from, a.why, true, a.tier, a.kind, a.detail, typed)
            JoinRest({ a.from }, a.why, a.tier, a.kind, a.detail)
        end
        return a ~= nil
    end
    local e = q or arrive
    local s, why = e.senders[i], q and q.why or arrive.reason
    if not q and #e.senders == 1 then
        arrive.isBack = true
    else
        table.remove(e.senders, i)
        e.from = e.senders[1]
        if q and #q.senders == 0 then table.remove(arriveQueue, n) end
        QueueEntry({ from = s, why = why, back = true, tier = s.tier, kind = e.kind, detail = e.detail, senders = { s } })
    end
    G.Raise({ name = s.name, class = s.class }, why, true, s.tier or 1, e.kind, e.detail, typed)
    if e.isBack or #e.senders == 0 then JoinRest({ s }, why, s.tier, e.kind, e.detail) end
    return true
end
-- Do you owe them one?
function G.Owes(name)
    local M = ns.Mugs
    if not (name and M) then return false end
    if arrive and arrive:IsShown() and arrive.senders and not (arrive.answered or arrive.isBack or arrive.sample) then
        local want = M.Key(M.ResolveName and M.ResolveName(name) or name)
        for _, s in ipairs(arrive.senders) do if M.Key(s.name) == want then return true end end
    end
    return Unseen(name) ~= nil or M.AnswerWaiting(name, true) ~= nil
end
function G.AnswerArrival(name, typed)
    if not (arrive and (arrive.state == "shown" or arrive:IsShown()) and arrive.senders and #arrive.senders > 0) or arrive.answered or arrive.isBack or arrive.sample
        or arrive.state == "flying" then
        return AnswerUnseen(name, typed)
    end
    local M = ns.Mugs
    local matchedIdx = nil
    if name and M then
        local want = M.Key(M.ResolveName and M.ResolveName(name) or name)
        for i, s in ipairs(arrive.senders) do
            if M.Key(s.name) == want then matchedIdx = i break end
        end
        if not matchedIdx then return AnswerUnseen(name, typed) end
    end
    if matchedIdx and #arrive.senders > 1 then
        local s = table.remove(arrive.senders, matchedIdx)
        G.Raise({ name = s.name, class = s.class }, arrive.reason, true, s.tier or arrive.tier, arrive.kind, arrive.detail, typed)
        if BackClink then BackClink(arrive, s.tier or arrive.tier, 1) end
        arrive.from = arrive.senders[1]
        if ApplyArriveText then ApplyArriveText() end
        return true
    end
    arrive.answered = true
    local list = matchedIdx and { arrive.senders[matchedIdx] } or arrive.senders
    local tier, n = arrive.tier or 1, #list
    local label = n > 1 and ("Raised back to " .. n .. " companions")
        or ("Raised back to " .. Inked(FirstName(list[1].name), list[1].class))
    for i, s in ipairs(list) do
        -- One emote total (first sender) and individual whispers back
        G.Raise({ name = s.name, class = s.class }, arrive.reason, true, s.tier or arrive.tier, arrive.kind, arrive.detail, typed or (i > 1))
    end
    if JoinRest(list, arrive.reason, tier, arrive.kind, arrive.detail) > 0 then
        label = "Joined " .. Inked(FirstName(list[1].name), list[1].class) .. "'s round"
    end
    if not (G.GroupCheers and G.GroupCheers(arrive, arrive.kind, arrive.detail, tier)) and BackClink then BackClink(arrive, tier, n) end
    CelebrateLeave(arrive, label)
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
        if arrive.sample then
            if arrive.answered or arrive.isBack then return end
            arrive.answered = true
            local s = arrive.senders and arrive.senders[1]
            local label = s and ("Raised back to " .. Inked(FirstName(s.name), s.class)) or "Raised back"
            if BackClink then BackClink(arrive, arrive.tier or 1, 1) end
            CelebrateLeave(arrive, label)
            if ns.Tour and ns.Tour.OnSampleAction then ns.Tour.OnSampleAction("mugarrive", "cheers") end
            return
        end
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
    -- Hiding the whole interface (Alt-Z, a cutscene) runs OnHide too, with the
    -- frame still marked shown: it goes on when the interface is back.
    arrive:SetScript("OnHide", function(self)
        if self:IsShown() then return end
        if self.icon then self.icon:Show() end
        if self.state == "shown" or self.state == "leaving" then
            self.state = "idle"
            self.phase = nil
            self:SetScript("OnUpdate", nil)
            if self.float then self.float:Hide() end
            CancelNudge(self)
        end
    end)
    arrive.state = "idle"
    -- Main flying mug (Tight Clink-Off-The-HUD 1.90 s & Twin-Mug Cheers Clink 2.24 s)
    fly = CreateFrame("Frame", "WarpathMugFly", UIParent)
    fly:SetFrameStrata("HIGH")
    fly:SetSize(86, 86)
    fly:EnableMouse(false)
    fly.leftMug = fly:CreateTexture(nil, "ARTWORK")
    fly.leftMug:SetTexture(ART .. "mug")
    fly.leftMug:Hide()
    fly.mug = fly:CreateTexture(nil, "ARTWORK")
    fly.mug:SetAllPoints()
    fly.mug:SetTexture(ART .. "mug")
    fly.ring = fly:CreateTexture(nil, "OVERLAY")
    fly.ring:SetTexture(ART .. "ring")
    fly.ring:SetBlendMode("ADD")
    fly.ring:SetVertexColor(1, 0.78, 0.22)
    fly.ring:SetAlpha(0)
    fly.ring:Hide()
    fly.clink = fly:CreateTexture(nil, "OVERLAY")
    fly.clink:SetTexture(ART .. "clink")
    fly.clink:SetBlendMode("ADD")
    fly.clink:SetSize(116, 116)
    fly.clink:SetPoint("CENTER", fly, "LEFT", 4, 4)
    fly.clink:SetAlpha(0)
    fly:SetScript("OnHide", function(self)
        if self:IsShown() then return end
        self:SetScript("OnUpdate", nil)
        if self.leftMug then self.leftMug:Hide() end
        if self.ring then self.ring:SetAlpha(0); self.ring:Hide() end
        if G.hidePip or G.landing then
            G.hidePip, G.landing = nil, nil
            G.CounterRefresh()
        end
        -- put away before it landed (the tour's cleanup): the card still comes
        local impact = self.impact
        self.impact = nil
        if impact and arrive.state == "flying" and not arrive.sample then impact() end
    end)
    fly:Hide()
    -- Chain-clink mini mug (1.10 s off the open toast card)
    chainFly = CreateFrame("Frame", "WarpathMugChainFly", UIParent)
    chainFly:SetFrameStrata("HIGH")
    chainFly:SetSize(68, 68)
    chainFly:EnableMouse(false)
    chainFly.mug = chainFly:CreateTexture(nil, "ARTWORK")
    chainFly.mug:SetAllPoints()
    chainFly.mug:SetTexture(ART .. "mug")
    chainFly.clink = chainFly:CreateTexture(nil, "OVERLAY")
    chainFly.clink:SetTexture(ART .. "clink")
    chainFly.clink:SetBlendMode("ADD")
    chainFly.clink:SetSize(88, 88)
    chainFly.clink:SetPoint("CENTER", chainFly, "LEFT", 4, 4)
    chainFly.clink:SetAlpha(0)
    chainFly:Hide()
end

-- Shared easing helpers for bouncy slow-mo anticipation -> acceleration
local function Anticipate(u, s)
    s = s or 1.25
    return (s + 1) * u * u * u - s * u * u
end
local function EaseInOutQuad(v)
    return v < 0.5 and 2 * v * v or 1 - 2 * (1 - v) ^ 2
end
local function EaseInOutCubic(v)
    return v < 0.5 and 4 * v * v * v or 1 - (-2 * v + 2) ^ 3 / 2
end
-- Fast slam into squash (1.0), slow-mo hitstop linger (1.0 -> 0.86), then spring
-- back through 0 with a subtle tall-stretch overshoot (-0.18).
local function ImpactSpring(u)
    if u < 0.22 then
        local q = u / 0.22
        return 1 - (1 - q) * (1 - q)
    elseif u < 0.65 then
        local q = (u - 0.22) / 0.43
        return 1 - 0.14 * q * q
    else
        local q = (u - 0.65) / 0.35
        return 0.86 * (1 - q) * (1 - q) - 0.18 * math.sin(math.pi * q) * (1 - q)
    end
end

-- Tight Clink-Off-The-HUD timeline (1.90 s: slow-mo wind-up -> accelerate in,
-- hitstop squash/spring bounce, bouncy cheers tip, slow-mo release -> zip to pip)
-- and Twin-Mug Cheers Clink (2.24 s) when isBack == true:
--  isBack:
--   0.00-0.44 Slow-mo wind-up -> accelerating convergence (both mugs anticipate & snap in)
--   0.44-0.80 Hitstop twin rim-to-rim CLINK! (squash, linger, bounce, ring, 8 foam, card)
--   0.80-1.48 Bouncy cheers tip-back with soft apex hang
--   1.48-2.24 Merge into mug2 and slow-mo release -> zip-arc into Mug Pip (+1)
local T1, T2, T3, T4 = 0.38, 0.72, 1.30, 1.90
local BT1, BT2, BT3, BT4 = 0.44, 0.80, 1.48, 2.24
local function Fly(targetFrame, onImpact, tier, silent, isBack)
    local R = G.TIER[tier or 1] or G.TIER[1]
    local tk = ScreenScale(targetFrame)
    local x1 = (targetFrame:GetRight() or 200) * tk
    local y1 = ((targetFrame:GetTop() or 400) - math.min(34, (targetFrame:GetHeight() or 100) * 0.35)) * tk
    local targetPip = ActivePip()
    local px, py = PipPos(targetPip)
    for i = 1, 10 do
        drops[i] = drops[i] or fly:CreateTexture(nil, "OVERLAY")
        drops[i]:SetTexture(ART .. "foam")
        drops[i]:Hide()
    end
    fly.t = 0
    fly.impact = onImpact
    local impacted = false
    -- on the clock, not on a frame drawn during the clink: a stutter can skip that
    local function Impact(self, nudge)
        if impacted then return end
        impacted, self.impact = true, nil
        if not silent then Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1]) end
        -- Show/dock the card BEFORE nudging the HUD so arrive.home doesn't capture a nudged offset
        if onImpact then onImpact() end
        Nudge(targetFrame, nudge)
    end
    if isBack then
        local SZ = 84
        local meetX, meetY = x1 + 84, y1 - 4
        fly:ClearAllPoints()
        fly:SetSize(1, 1)
        fly:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        fly:SetAlpha(1)
        fly.leftMug:SetTexture(ART .. "mug")
        Mirror(fly.leftMug, true)
        fly.leftMug:SetAlpha(0)
        fly.leftMug:Show()
        fly.mug:SetTexture(ART .. "mug")
        Mirror(fly.mug, false)
        fly.mug:SetAlpha(0)
        fly.mug:Show()
        fly.clink:SetAlpha(0)
        fly.ring:SetAlpha(0)
        fly.ring:Show()
        fly:Show()
        fly:SetScript("OnUpdate", function(self, el)
            self.t = self.t + el
            local t = self.t
            if t >= BT1 then Impact(self, 3.0) end
            if t < BT1 then
                local v = t / BT1
                local u = Anticipate(v, 1.15)
                local lx = (x1 - 12) + (meetX - 28 - (x1 - 12)) * u
                local ly = y1 + (meetY - y1) * v + 24 * math.sin(math.pi * v)
                local ls = 42 + (SZ - 42) * v
                self.leftMug:ClearAllPoints()
                self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", lx, ly)
                self.leftMug:SetSize(ls, ls)
                self.leftMug:SetAlpha(math.min(1, t / 0.12))
                Rot(self.leftMug, -22 * u)
                local rx = (meetX + 160) + (meetX + 28 - (meetX + 160)) * u
                local ry = (meetY + 50) + (meetY - (meetY + 50)) * v + 22 * math.sin(math.pi * v)
                self.mug:ClearAllPoints()
                self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", rx, ry)
                self.mug:SetSize(SZ, SZ)
                self.mug:SetAlpha(math.min(1, t / 0.14))
                Rot(self.mug, -28 + 50 * u)
            elseif t < BT2 then
                local u = (t - BT1) / (BT2 - BT1)
                local sq = ImpactSpring(u)
                local sw = SZ * (1 + 0.18 * sq)
                local sh = SZ * (1 - 0.16 * sq)
                self.leftMug:ClearAllPoints()
                self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX - 25 - 6 * (1 - sq), meetY)
                self.leftMug:SetSize(sw, sh)
                self.leftMug:SetAlpha(1)
                Rot(self.leftMug, -22 * sq)
                self.mug:ClearAllPoints()
                self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + 25 + 6 * (1 - sq), meetY)
                self.mug:SetSize(sw, sh)
                self.mug:SetAlpha(1)
                Rot(self.mug, 22 * sq)
            elseif t < BT3 then
                local u = (t - BT2) / (BT3 - BT2)
                local lift = math.sin(math.pi * u) ^ 0.85
                local s = SZ * (1 + 0.16 * lift)
                self.leftMug:ClearAllPoints()
                self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX - 31 - 12 * lift, meetY + 14 * lift)
                self.leftMug:SetSize(s, s)
                Rot(self.leftMug, 18 * lift)
                self.mug:ClearAllPoints()
                self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + 31 + 12 * lift, meetY + 14 * lift)
                self.mug:SetSize(s, s)
                Rot(self.mug, -18 * lift)
            elseif t < BT4 then
                local v = (t - BT3) / (BT4 - BT3)
                local u = EaseInOutCubic(v)
                self.leftMug:Hide()
                self.mug:SetTexture(ART .. "mug2")
                Mirror(self.mug, false)
                px, py = PipPos(targetPip)
                local x = meetX + (px - meetX) * u
                local y = meetY + (py - meetY) * u + 32 * math.sin(math.pi * u)
                local s = (SZ + 4) + (LandSize(targetPip, 16) - (SZ + 4)) * u
                self.mug:ClearAllPoints()
                self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
                self.mug:SetSize(s, s)
                self.mug:SetAlpha(1)
                Rot(self.mug, 10 * u)
            else
                self:SetScript("OnUpdate", nil)
                self.clink:SetAlpha(0)
                self.ring:SetAlpha(0)
                self.ring:Hide()
                self.leftMug:Hide()
                for _, d in ipairs(drops) do d:Hide() end
                G.hidePip, G.landing = nil, nil
                self:Hide()
                G.CounterRefresh()
                PopPip(targetPip or ActivePip())
                return
            end
            local c = t - BT1
            if c > 0 and c < 0.68 then
                local u = c / 0.68
                local eu = 1 - (1 - u) ^ 2
                local cs = 140 * (0.50 + 0.55 * u)
                self.clink:ClearAllPoints()
                self.clink:SetPoint("CENTER", self, "BOTTOMLEFT", meetX, meetY + 14)
                self.clink:SetSize(cs, cs)
                self.clink:SetAlpha(1 - u)
                Rot(self.clink, -16 * u)
                local rs = 46 + 108 * eu
                self.ring:ClearAllPoints()
                self.ring:SetPoint("CENTER", self, "BOTTOMLEFT", meetX, meetY + 12)
                self.ring:SetSize(rs, rs)
                self.ring:SetAlpha((1 - u) * 0.78)
                for i = 1, 8 do
                    local d = drops[i]
                    local a = math.rad(170 - (i - 1) * 160 / 7)
                    local sp = 88 * (0.85 + ((i - 1) % 3) * 0.14)
                    local sz = (11.5 + ((i - 1) % 2) * 2.5) * (1 - 0.25 * u)
                    d:ClearAllPoints()
                    d:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + math.cos(a) * sp * u, meetY + 16 + math.sin(a) * sp * u + 34 * u - 118 * u * u)
                    d:SetSize(sz, sz)
                    d:SetAlpha((1 - u) * 0.95)
                    d:Show()
                end
            elseif c >= 0.68 and (self.clink:GetAlpha() > 0 or self.ring:GetAlpha() > 0) then
                self.clink:SetAlpha(0)
                self.ring:SetAlpha(0)
                for _, d in ipairs(drops) do d:Hide() end
            end
        end)
        return
    end
    local MUGSZ = R.size
    local sqW, sqH = tier == 3 and 1.28 or 1.22, tier == 3 and 0.74 or 0.80
    fly.leftMug:Hide()
    fly.ring:SetAlpha(0)
    fly.ring:Hide()
    fly.mug:ClearAllPoints()
    fly.mug:SetAllPoints(fly)
    fly.mug:SetTexture(ART .. R.tex)
    fly.mug:SetAlpha(1)
    Mirror(fly.mug, false)
    fly.clink:ClearAllPoints()
    fly.clink:SetPoint("CENTER", fly, "LEFT", 4, 4)
    local x0, y0 = x1 + 156, y1 + 56
    fly:SetAlpha(0)
    fly:Show()
    fly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        local x, y, w, h, deg = x1, y1, MUGSZ, MUGSZ, 0
        if t >= T1 then Impact(self, R.nudge) end
        if t < T1 then
            local v = t / T1
            local u = Anticipate(v, 1.25)
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * v * v + 22 * math.sin(math.pi * v)
            deg = 28 - 42 * u
            self:SetAlpha(math.min(1, t / 0.12))
        elseif t < T2 then
            local u = (t - T1) / (T2 - T1)
            local sq = ImpactSpring(u)
            w = MUGSZ * (1 + (sqW - 1) * sq)
            h = MUGSZ * (1 + (sqH - 1) * sq)
            deg = -14 * sq
        elseif t < T3 then
            local u = (t - T2) / (T3 - T2)
            local bounce = math.sin(math.pi * u) ^ 0.85
            x = x1 + 18 * math.sin(math.pi * math.min(1, u * 0.92))
            local peak = 1 + 0.20 * bounce
            w, h = MUGSZ * peak, MUGSZ * peak
            deg = 26 * bounce
        elseif t < T4 then
            local v = (t - T3) / (T4 - T3)
            local u = EaseInOutCubic(v)
            px, py = PipPos(targetPip)
            x = x1 + (px - x1) * u
            y = y1 + (py - y1) * u + 30 * math.sin(math.pi * u)
            w = MUGSZ + (LandSize(targetPip, 15) - MUGSZ) * u
            h = w
        else
            self:SetScript("OnUpdate", nil)
            self.clink:SetAlpha(0)
            for _, d in ipairs(drops) do d:Hide() end
            G.hidePip, G.landing = nil, nil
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
        if c > 0 and c < 0.62 then
            local u = c / 0.62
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
        elseif c >= 0.62 and self.clink:GetAlpha() > 0 then
            self.clink:SetAlpha(0)
            for _, d in ipairs(drops) do d:Hide() end
        end
    end)
end

-- Two-Mug Cheers Clink on Raise back (2.58 s, Concept A):
--  0.00-0.40 Slow-mo wind-up -> accelerating hop-up convergence
--  0.40-0.78 Hitstop rim-to-rim CLINK! (squash, linger, bounce, clink sound, starburst, amber ring, 8 foam)
--  0.78-1.38 Victory cheers tip-back of both mugs (soft apex hang)
--  1.38-1.92 Their mug zips to Mug Pip while your mug coils back in slow-mo & holds
--  1.92-2.58 Mug Pip pops and your mug accelerates out up-and-right (fan volley on bursts)
local B1, B2, B3, B4, B5 = 0.40, 0.78, 1.38, 1.92, 2.58
BackClink = function(cardFrame, tier, sendCount)
    if not backFly then
        backFly = CreateFrame("Frame", "WarpathMugBack", UIParent)
        backFly:SetFrameStrata("HIGH")
        backFly:SetSize(1, 1)
        backFly:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        backFly:EnableMouse(false)
        backFly.leftMug = backFly:CreateTexture(nil, "ARTWORK")
        backFly.rightMug = backFly:CreateTexture(nil, "ARTWORK")
        backFly.ring = backFly:CreateTexture(nil, "OVERLAY")
        backFly.ring:SetTexture(ART .. "ring")
        backFly.ring:SetBlendMode("ADD")
        backFly.ring:SetVertexColor(1, 0.78, 0.22)
        backFly.clink = backFly:CreateTexture(nil, "OVERLAY")
        backFly.clink:SetTexture(ART .. "clink")
        backFly.clink:SetBlendMode("ADD")
        for i = 1, 8 do
            backDrops[i] = backFly:CreateTexture(nil, "OVERLAY")
            backDrops[i]:SetTexture(ART .. "foam")
            backDrops[i]:Hide()
        end
        for i = 1, 4 do
            backFans[i] = backFly:CreateTexture(nil, "ARTWORK")
            backFans[i]:SetTexture(ART .. "mug")
            backFans[i]:Hide()
        end
        backFly:SetScript("OnHide", function(self)
            if self:IsShown() then return end
            self:SetScript("OnUpdate", nil)
            self.clink:SetAlpha(0)
            self.ring:SetAlpha(0)
            for _, d in ipairs(backDrops) do d:Hide() end
            for _, fm in ipairs(backFans) do fm:Hide() end
        end)
        backFly:Hide()
    end
    local R = G.TIER[tier or 1] or G.TIER[1]
    local SZ = tier == 3 and 96 or tier == 2 and 88 or 80
    local nSend = math.min(4, math.max(1, sendCount or 1))
    local targetPip = ActivePip()
    local ak = ScreenScale(cardFrame)
    local cL = (cardFrame and cardFrame:GetLeft() or 26) * ak
    local cR = (cardFrame and cardFrame:GetRight() or 236) * ak
    local cT = (cardFrame and cardFrame:GetTop() or 400) * ak
    local cB = (cardFrame and cardFrame:GetBottom() or 324) * ak
    local iconX, iconY = cL + 27 * ak, cT - 26 * ak
    local btnX, btnY = cR - 64 * ak, cB + 19 * ak
    local meetX, meetY = cR + 84, (cT + cB) * 0.5 + 10
    local flipLeft = R.tex == "mug"
    backFly.leftMug:SetTexture(ART .. R.tex)
    Mirror(backFly.leftMug, flipLeft)
    backFly.leftMug:SetAlpha(1)
    backFly.leftMug:Show()
    backFly.rightMug:SetTexture(ART .. "mug")
    Mirror(backFly.rightMug, false)
    backFly.rightMug:SetAlpha(0)
    backFly.rightMug:Show()
    backFly.clink:SetAlpha(0)
    backFly.ring:SetAlpha(0)
    for _, d in ipairs(backDrops) do d:Hide() end
    for _, fm in ipairs(backFans) do fm:Hide() end
    backFly.t = 0
    backFly:Show()
    local clinked, popped = false, false
    backFly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        if t < B1 then
            local v = t / B1
            local u = Anticipate(v, 1.10)
            local lx = iconX + (meetX - 28 - iconX) * u
            local ly = iconY + (meetY - iconY) * v + 30 * math.sin(math.pi * v)
            local ls = 48 + (SZ - 48) * v
            self.leftMug:ClearAllPoints()
            self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", lx, ly)
            self.leftMug:SetSize(ls, ls)
            Rot(self.leftMug, -20 * u)
            local rx = (btnX + 124) + (meetX + 28 - (btnX + 124)) * u
            local ry = (btnY - 18) + (meetY - (btnY - 18)) * v + 26 * math.sin(math.pi * v)
            local rs = 46 + (SZ - 46) * v
            self.rightMug:ClearAllPoints()
            self.rightMug:SetPoint("CENTER", self, "BOTTOMLEFT", rx, ry)
            self.rightMug:SetSize(rs, rs)
            self.rightMug:SetAlpha(math.min(1, t / 0.14))
            Rot(self.rightMug, 24 - 4 * u)
        elseif t < B2 then
            local u = (t - B1) / (B2 - B1)
            local sq = ImpactSpring(u)
            if not clinked then
                clinked = true
                Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1])
                if cardFrame and cardFrame:IsShown() then Nudge(cardFrame, 3.0) end
            end
            local sw, sh = SZ * (1 + 0.18 * sq), SZ * (1 - 0.16 * sq)
            self.leftMug:ClearAllPoints()
            self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX - 25 - 6 * (1 - sq), meetY)
            self.leftMug:SetSize(sw, sh)
            Rot(self.leftMug, -20 * sq)
            self.rightMug:ClearAllPoints()
            self.rightMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + 25 + 6 * (1 - sq), meetY)
            self.rightMug:SetSize(sw, sh)
            self.rightMug:SetAlpha(1)
            Rot(self.rightMug, 20 * sq)
        elseif t < B3 then
            local u = (t - B2) / (B3 - B2)
            local lift = math.sin(math.pi * u) ^ 0.85
            local s = SZ * (1 + 0.16 * lift)
            self.leftMug:ClearAllPoints()
            self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX - 31 - 12 * lift, meetY + 14 * lift)
            self.leftMug:SetSize(s, s)
            Rot(self.leftMug, 16 * lift)
            self.rightMug:ClearAllPoints()
            self.rightMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + 31 + 12 * lift, meetY + 14 * lift)
            self.rightMug:SetSize(s, s)
            Rot(self.rightMug, -18 * lift)
        elseif t < B4 then
            local v = (t - B3) / (B4 - B3)
            local u = EaseInOutCubic(v)
            local px, py = PipPos(targetPip)
            local lx = (meetX - 31) + (px - (meetX - 31)) * u
            local ly = meetY + (py - meetY) * u + 30 * math.sin(math.pi * u)
            local ls = SZ + (LandSize(targetPip, 16) - SZ) * u
            self.leftMug:ClearAllPoints()
            self.leftMug:SetPoint("CENTER", self, "BOTTOMLEFT", lx, ly)
            self.leftMug:SetSize(ls, ls)
            self.leftMug:SetAlpha(1)
            Rot(self.leftMug, 10 * u)
            -- Slow-mo pull-back coil (winds back smoothly, then holds compressed briefly)
            local cv = math.min(1, v / 0.78)
            local cu = EaseInOutQuad(cv)
            self.rightMug:ClearAllPoints()
            self.rightMug:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + 31 - 20 * cu, meetY - 8 * cu)
            self.rightMug:SetSize(SZ * (1 - 0.14 * cu), SZ * (1 + 0.12 * cu))
            self.rightMug:SetAlpha(1)
            Rot(self.rightMug, 22 * cu)
        elseif t < B5 then
            if not popped then
                popped = true
                self.leftMug:Hide()
                PopPip(targetPip or ActivePip())
            end
            local u = (t - B4) / (B5 - B4)
            if nSend == 1 then
                local seu = u ^ 1.75
                local sx = (meetX + 11) + 210 * seu
                local sy = (meetY - 8) + 76 * seu + 28 * math.sin(math.pi * u)
                local ss = SZ + (46 - SZ) * seu
                self.rightMug:ClearAllPoints()
                self.rightMug:SetPoint("CENTER", self, "BOTTOMLEFT", sx, sy)
                self.rightMug:SetSize(ss, ss)
                self.rightMug:SetAlpha(math.min(1, math.max(0, (1 - u) * 1.35)))
                Rot(self.rightMug, 22 - 58 * seu)
            else
                self.rightMug:Hide()
                for i = 1, nSend do
                    local fm = backFans[i]
                    local delay = (i - 1) * 0.08
                    local su = math.max(0, math.min(1, (u - delay) / (1 - delay)))
                    if su > 0 then
                        local seu = su ^ 1.75
                        local fanY = (i - (nSend + 1) * 0.5) * 38
                        local sx = (meetX + 11) + 210 * seu
                        local sy = (meetY - 8) + 76 * seu + 28 * math.sin(math.pi * su) - fanY * seu
                        local ss = SZ * 0.80 + (42 - SZ * 0.80) * seu
                        fm:ClearAllPoints()
                        fm:SetPoint("CENTER", self, "BOTTOMLEFT", sx, sy)
                        fm:SetSize(ss, ss)
                        fm:SetAlpha(math.min(1, math.max(0, (1 - su) * 1.35)))
                        Rot(fm, 22 - 58 * seu)
                        fm:Show()
                    end
                end
            end
        else
            if not popped then
                popped = true
                self.leftMug:Hide()
                PopPip(targetPip or ActivePip())
            end
            self:Hide()
            return
        end
        local c = t - B1
        if c > 0 and c < 0.72 then
            local u = c / 0.72
            local eu = 1 - (1 - u) ^ 2
            local cs = 138 * (0.50 + 0.55 * u)
            self.clink:ClearAllPoints()
            self.clink:SetPoint("CENTER", self, "BOTTOMLEFT", meetX, meetY + 16)
            self.clink:SetSize(cs, cs)
            self.clink:SetAlpha(1 - u)
            Rot(self.clink, -18 * u)
            local rs = 44 + 108 * eu
            self.ring:ClearAllPoints()
            self.ring:SetPoint("CENTER", self, "BOTTOMLEFT", meetX, meetY + 14)
            self.ring:SetSize(rs, rs)
            self.ring:SetAlpha((1 - u) * 0.75)
            for i = 1, 8 do
                local d = backDrops[i]
                local a = math.rad(170 - (i - 1) * 160 / 7)
                local sp = 88 * (0.85 + ((i - 1) % 3) * 0.14)
                local sz = (11.5 + ((i - 1) % 2) * 2.5) * (1 - 0.25 * u)
                d:ClearAllPoints()
                d:SetPoint("CENTER", self, "BOTTOMLEFT", meetX + math.cos(a) * sp * u, meetY + 16 + math.sin(a) * sp * u + 34 * u - 120 * u * u)
                d:SetSize(sz, sz)
                d:SetAlpha((1 - u) * 0.95)
                d:Show()
            end
        elseif c >= 0.72 and (self.clink:GetAlpha() > 0 or self.ring:GetAlpha() > 0) then
            self.clink:SetAlpha(0)
            self.ring:SetAlpha(0)
            for _, d in ipairs(backDrops) do d:Hide() end
        end
    end)
end

-- Clean Send-Out launch when initiating a mug (Offer [Raise a mug], Mug Pip,
-- or /toast): slow-mo pull-back & brief hold -> accelerating release -> ballistic
-- arc out (1.56 s — intentionally no clink starburst, no cheers tip, and no sound).
local S1, S2, S3 = 0.48, 0.78, 1.56
SendOut = function(origin, tier)
    if not (origin and origin.IsShown and origin:IsShown()) then return end
    if not sendFly then
        sendFly = CreateFrame("Frame", "WarpathMugSend", UIParent)
        sendFly:SetFrameStrata("HIGH")
        sendFly:SetSize(1, 1)
        sendFly:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        sendFly:EnableMouse(false)
        sendFly.mug = sendFly:CreateTexture(nil, "ARTWORK")
        for i = 1, 3 do
            sendPuffs[i] = sendFly:CreateTexture(nil, "OVERLAY")
            sendPuffs[i]:SetTexture(ART .. "foam")
            sendPuffs[i]:Hide()
        end
        sendFly:SetScript("OnHide", function(self)
            if self:IsShown() then return end
            self:SetScript("OnUpdate", nil)
            for _, p in ipairs(sendPuffs) do p:Hide() end
        end)
        sendFly:Hide()
    end
    local R = G.TIER[tier or 1] or G.TIER[1]
    local SZ = tier == 3 and 92 or tier == 2 and 84 or 76
    local ok = ScreenScale(origin)
    local l, r, t0, b0 = origin:GetLeft(), origin:GetRight(), origin:GetTop(), origin:GetBottom()
    local sx = (l and r) and ((l + r) * 0.5 * ok) or ((l or 140) * ok + 16)
    local sy = (t0 and b0) and ((t0 + b0) * 0.5 * ok) or ((t0 or 380) * ok - 10)
    if origin == ActivePip() then PopPip(origin) end
    sendFly.mug:SetTexture(ART .. R.tex)
    Mirror(sendFly.mug, false)
    for _, p in ipairs(sendPuffs) do p:Hide() end
    sendFly.t = 0
    sendFly:Show()
    sendFly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        if t < S1 then
            local v = math.min(1, (t / S1) / 0.72)
            local u = EaseInOutQuad(v)
            local x = sx - 26 * u
            local y = sy - 11 * u
            local sc = 0.58 + 0.42 * u
            self.mug:ClearAllPoints()
            self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
            self.mug:SetSize(SZ * sc * (1 - 0.16 * u), SZ * sc * (1 + 0.14 * u))
            self.mug:SetAlpha(math.min(1, t / 0.12))
            Rot(self.mug, 26 * u)
        elseif t < S2 then
            local u = (t - S1) / (S2 - S1)
            local eu = u * u
            local x = (sx - 26) + 80 * eu
            local y = (sy - 11) + 28 * eu
            self.mug:ClearAllPoints()
            self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
            self.mug:SetSize(SZ * (1.26 - 0.20 * eu), SZ * (0.78 + 0.18 * eu))
            self.mug:SetAlpha(1)
            Rot(self.mug, 26 - 56 * eu)
        elseif t < S3 then
            local u = (t - S2) / (S3 - S2)
            local eu = 1 - (1 - u) ^ 1.6
            local x = sx + 54 + 215 * eu
            local y = sy + 17 + 88 * u + 32 * math.sin(math.pi * u)
            local s = SZ + (38 - SZ) * u
            self.mug:ClearAllPoints()
            self.mug:SetPoint("CENTER", self, "BOTTOMLEFT", x, y)
            self.mug:SetSize(s, s)
            self.mug:SetAlpha(math.min(1, math.max(0, (1 - u) * 1.45)))
            Rot(self.mug, -30 - 20 * u)
            for i = 1, 3 do
                local pf = sendPuffs[i]
                local pu = u - i * 0.07
                if pu > 0 and pu < 1 then
                    local peu = 1 - (1 - pu) ^ 1.6
                    local px = sx + 54 + 215 * peu - 12
                    local py = sy + 17 + 88 * pu + 32 * math.sin(math.pi * pu) - 6
                    local ps = 14 - i * 2.2
                    pf:ClearAllPoints()
                    pf:SetPoint("CENTER", self, "BOTTOMLEFT", px, py)
                    pf:SetSize(ps, ps)
                    pf:SetAlpha((1 - u) * 0.50)
                    pf:Show()
                else
                    pf:Hide()
                end
            end
        else
            self:Hide()
        end
    end)
end

-- Bouncy 1.10 s chain-clink mini mug (slow-mo wind-up, hitstop impact, zip to pip)
local C1, C2, C3 = 0.30, 0.56, 1.10
local function ChainFly(tier)
    if not (arrive and arrive:IsShown() and arrive.state == "shown" and chainFly) then return end
    local R = G.TIER[tier or 1] or G.TIER[1]
    local SZ = R.mini
    chainFly.mug:SetTexture(ART .. R.tex)
    local ak = ScreenScale(arrive)
    local x1 = (arrive:GetRight() or 220) * ak
    local y1 = ((arrive:GetTop() or 400) - (arrive:GetHeight() or 76) * 0.5) * ak
    local x0, y0 = x1 + 124, y1 + 38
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
            local fu = math.min(1, t / 0.90)
            arrive.float:ClearAllPoints()
            arrive.float:SetPoint("LEFT", arrive, "RIGHT", 6, 20 * fu)
            arrive.float:SetAlpha(1 - fu)
            if fu >= 1 then arrive.float:Hide() end
        end
        if t < C1 then
            local v = t / C1
            local u = Anticipate(v, 1.15)
            x = x0 + (x1 - x0) * u
            y = y0 + (y1 - y0) * v * v + 16 * math.sin(math.pi * v)
            deg = 24 - 36 * u
            self:SetAlpha(math.min(1, t / 0.10))
        elseif t < C2 then
            local u = (t - C1) / (C2 - C1)
            local sq = ImpactSpring(u)
            w, h = SZ * (1 + 0.20 * sq), SZ * (1 - 0.18 * sq)
            deg = -12 * sq
            if not clinked then
                clinked = true
                Nudge(arrive, 3)
            end
        elseif t < C3 then
            local v = (t - C2) / (C3 - C2)
            local u = EaseInOutCubic(v)
            px, py = PipPos(targetPip)
            x = x1 + (px - x1) * u
            y = y1 + (py - y1) * u + 26 * math.sin(math.pi * u)
            w = SZ + (LandSize(targetPip, 14) - SZ) * u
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
        if c > 0 and c < 0.48 then
            local u = c / 0.48
            self.clink:SetAlpha(1 - u)
            self.clink:SetSize(88 * (0.55 + 0.45 * u), 88 * (0.55 + 0.45 * u))
            for i = 1, 6 do
                local d = chainDrops[i]
                local a = math.rad(200 - (i - 1) * 220 / 5)
                d:ClearAllPoints()
                d:SetPoint("CENTER", self, "LEFT", math.cos(a) * 58 * u + 6, math.sin(a) * 58 * u + 22 * u - 74 * u * u)
                d:SetSize(9.5, 9.5)
                d:SetAlpha(1 - u)
                d:Show()
            end
        elseif c >= 0.48 and self.clink:GetAlpha() > 0 then
            self.clink:SetAlpha(0)
            for _, d in ipairs(chainDrops) do d:Hide() end
        end
    end)
end

-- The group's cheers (Joe, Dec 28: "we now need a group cheers animation"): a
-- mug for each one in the round, yours in front. They gather beside the card
-- as if around a table, lean back, meet in the middle, tip back and drink;
-- then theirs go into the counter one after another and yours flies off.
local W1, W2, W3, W4, W5, W6 = 0.75, 1.10, 1.24, 1.68, 2.45, 3.25
local JIT = { 0, 0.7, -0.5, 0.9, -0.9, 0.35, -0.2, 0.6, -0.75, 0.15 }   -- nobody moves quite alike
local roundFly
G.ROUND_MAX = 10
function G.RoundClink(card, n, tier, silent, onImpact)
    if not (card and card.GetRight) then if onImpact then onImpact() end return end
    if not roundFly then
        roundFly = CreateFrame("Frame", "WarpathMugRound", UIParent)
        roundFly:SetFrameStrata("HIGH")
        roundFly:SetSize(1, 1)
        roundFly:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 0, 0)
        roundFly:EnableMouse(false)
        roundFly.mugs, roundFly.drops = {}, {}
        for i = 1, G.ROUND_MAX do
            roundFly.mugs[i] = roundFly:CreateTexture(nil, "ARTWORK")
            roundFly.mugs[i]:SetTexture(ART .. "mug")
        end
        for i = 1, 14 do
            roundFly.drops[i] = roundFly:CreateTexture(nil, "OVERLAY")
            roundFly.drops[i]:SetTexture(ART .. "foam")
        end
        for _, k in ipairs({ "ring", "clink" }) do
            local x = roundFly:CreateTexture(nil, "OVERLAY")
            x:SetTexture(ART .. k)
            x:SetBlendMode("ADD")
            roundFly[k] = x
        end
        roundFly.ring:SetVertexColor(1, 0.78, 0.22)
        roundFly:SetScript("OnHide", function(self)
            if self:IsShown() then return end
            self:SetScript("OnUpdate", nil)
            for _, m in ipairs(self.mugs) do m:Hide() end
            for _, d in ipairs(self.drops) do d:Hide() end
            if G.hidePip or G.landing then
                G.hidePip, G.landing = nil, nil
                G.CounterRefresh()
            end
            local impact = self.impact
            self.impact = nil
            if impact and arrive and arrive.state == "flying" and not arrive.sample then impact() end
        end)
        roundFly:Hide()
    end
    n = math.max(2, math.min(G.ROUND_MAX, n or 3))
    local k = ScreenScale(card)
    local SZ = math.max(56, 86 - 3.5 * (n - 2))
    local RX, RY = 22 + 6.5 * n, 9 + 1.6 * n
    -- how far from the middle: around the table, and as the rims meet
    local rest, meet = math.min(1.55, 1.1 + 22 / RX), math.min(0.95, (38 + 2 * n) / RX)
    local out = RX * rest + SZ * 0.55
    local cx = (card:GetRight() or 220) * k + out + 4
    local wide = UIParent:GetWidth()
    if wide and cx + out > wide then cx = (card:GetLeft() or 0) * k - out - 4 end   -- no room on the right
    local cy = ((card:GetTop() or 400) + (card:GetBottom() or 320)) * 0.5 * k + 6
    local pip = ActivePip()
    local seats, order = {}, {}
    for i = 1, n do
        -- around the table from you at the front right; no two spaced alike
        local a = math.rad(-52 + (i - 1) * 360 / n + (i > 1 and JIT[i] * 7 or 0))
        seats[i] = { c = math.cos(a), s = math.sin(a), j = JIT[i], size = SZ * (1 - 0.13 * math.sin(a)) }
        order[i] = i
    end
    table.sort(order, function(a, b) return seats[a].s > seats[b].s end)   -- the far side first, behind the rest
    for z, i in ipairs(order) do
        local m = roundFly.mugs[i]
        m:SetDrawLayer("ARTWORK", z - 5)
        Mirror(m, seats[i].c < 0)
        m:SetAlpha(0)
        m:Show()
    end
    for i = n + 1, G.ROUND_MAX do roundFly.mugs[i]:Hide() end
    for _, d in ipairs(roundFly.drops) do d:Hide() end
    roundFly.clink:SetAlpha(0)
    roundFly.ring:SetAlpha(0)
    roundFly.t, roundFly.impact = 0, onImpact
    local hit, landed = false, 0
    local function Put(i, x, y, w, h, deg, alpha)
        local m = roundFly.mugs[i]
        m:ClearAllPoints()
        m:SetPoint("CENTER", roundFly, "BOTTOMLEFT", x, y)
        m:SetSize(w, h)
        m:SetAlpha(math.max(0, math.min(1, alpha)))
        Rot(m, deg)
    end
    roundFly:Show()
    roundFly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        if t >= W3 and not hit then
            hit, self.impact = true, nil
            if not silent then
                Play(ns.SOUNDS.mug[2])
                if tier == 3 then Play(ns.SOUNDS.mug[3]) end
            end
            if onImpact then onImpact() end
            Nudge(card, 4)
        end
        for i, s in ipairs(seats) do
            local lean = s.c * 20   -- the rim towards the middle
            local x, y = cx, cy
            if t < W1 then
                local v = math.max(0, math.min(1, (t - 0.10 - 0.09 * s.j) / (W1 - 0.22)))
                local u = 1 - (1 - v) ^ 3
                local r = rest + 65 / RX * (1 - u)
                Put(i, x + s.c * RX * r, y + s.s * RY * r - 34 * (1 - u) + 10 * math.sin(math.pi * v),
                    s.size * (0.6 + 0.4 * u), s.size * (0.6 + 0.4 * u), -lean * 0.8 * u, v * 3)
            elseif t < W2 then
                local u = EaseInOutQuad((t - W1) / (W2 - W1))
                Put(i, x + s.c * RX * (rest + 0.35 * u), y + s.s * RY * (rest + 0.35 * u) - 5 * u, s.size, s.size, -lean * (0.8 + 0.7 * u), 1)
            elseif t < W3 then
                local u = ((t - W2) / (W3 - W2)) ^ 2
                Put(i, x + s.c * RX * (rest + 0.35 - (rest + 0.35 - meet) * u), y + s.s * RY * (rest + 0.35 - (rest + 0.35 - meet) * u) - 5 + 15 * u, s.size, s.size, -lean * 1.5 + lean * 2.6 * u, 1)
            elseif t < W4 then
                local q = ImpactSpring((t - W3) / (W4 - W3))
                Put(i, x + s.c * RX * (meet - 0.07 * q), y + s.s * RY * meet + 10 + 3 * q, s.size * (1 - 0.10 * q), s.size * (1 + 0.09 * q), lean * 1.1, 1)
            elseif t < W5 then
                local v = math.max(0, math.min(1, (t - W4 - 0.03 * (1 + s.j)) / (W5 - W4 - 0.08)))
                local u = math.sin(math.pi * v * 0.5)
                Put(i, x + s.c * RX * (meet + (rest - 0.10 - meet) * u), y + s.s * RY * (meet + (rest - 0.10 - meet) * u) + 10 + 14 * math.sin(math.pi * v),
                    s.size, s.size, lean * 1.1 - (lean * 1.1 + (s.c < 0 and -26 or 26)) * math.sin(math.pi * math.min(1, v * 1.15)), 1)
            else
                local wait = i == 1 and 0.30 or 0.30 * (i - 2) / math.max(1, n - 2)
                local v = math.max(0, math.min(1, (t - W5 - wait * (W6 - W5)) / ((W6 - W5) * 0.68)))
                local x0, y0 = x + s.c * RX * (rest - 0.10), y + s.s * RY * (rest - 0.10) + 10
                if i == 1 then   -- yours is off to them
                    local u = v ^ 1.75
                    Put(i, x0 + 190 * u, y0 + 76 * u + 28 * math.sin(math.pi * v), s.size + (44 - s.size) * u, s.size + (44 - s.size) * u, -58 * u, (1 - v) * 1.35)
                else
                    local u = EaseInOutCubic(v)
                    local px, py = PipPos(pip)
                    local w = s.size + (LandSize(pip, 14) - s.size) * u
                    Put(i, x0 + (px - x0) * u, y0 + (py - y0) * u + 34 * math.sin(math.pi * u), w, w, 0, v >= 1 and 0 or 1)
                    if v >= 1 and landed < i - 1 then
                        landed = i - 1
                        PopPip(pip or ActivePip())
                    end
                end
            end
        end
        local c = (t - W3) / 0.80
        if c > 0 and c < 1 then
            local eu = 1 - (1 - c) ^ 2
            local big = SZ * 1.3 + RX
            self.clink:ClearAllPoints()
            self.clink:SetPoint("CENTER", self, "BOTTOMLEFT", cx, cy + SZ * 0.42)
            self.clink:SetSize(big * (0.55 + 0.65 * c), big * (0.55 + 0.65 * c))
            self.clink:SetAlpha(1 - c)
            Rot(self.clink, -18 * c)
            self.ring:ClearAllPoints()
            self.ring:SetPoint("CENTER", self, "BOTTOMLEFT", cx, cy + SZ * 0.38)
            self.ring:SetSize(40 + big * 0.85 * eu, 40 + big * 0.85 * eu)
            self.ring:SetAlpha((1 - c) ^ 1.6 * 0.6)
            for i, d in ipairs(self.drops) do
                local j = JIT[(i - 1) % #JIT + 1]
                local a = math.rad(172 - (i - 1) * 164 / 13 + 6 * j)
                local sp = (big * 0.62) * (0.95 + 0.25 * j)
                d:ClearAllPoints()
                d:SetPoint("CENTER", self, "BOTTOMLEFT", cx + math.cos(a) * sp * c, cy + SZ * 0.42 + math.sin(a) * sp * c + 44 * c - 135 * c * c)
                d:SetSize((12 + 2.5 * j) * (1 - 0.25 * c), (12 + 2.5 * j) * (1 - 0.25 * c))
                d:SetAlpha((1 - c) * 0.95)
                d:Show()
            end
        elseif c >= 1 and self.clink:GetAlpha() > 0 then
            self.clink:SetAlpha(0)
            self.ring:SetAlpha(0)
            for _, d in ipairs(self.drops) do d:Hide() end
        end
        if t >= W6 then self:Hide() end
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
        f.clink:SetAlpha(math.max(0, 1 - t / 0.38))
        f.clink:SetSize(size * (0.6 + t), size * (0.6 + t))
        if t >= 0.38 then tk:Cancel() f.clinkTicker = nil end
    end)
end

-- "Karoney's round for you, Sneedle and Plains"; on a Cheers: "Sneedle joined in"
local function RoundWords(mates)
    local list = arrive.senders
    if arrive.sample or #list == 0 then return nil end
    if arrive.isBack then
        if not ns.Mugs.BigRound(arrive.kind, arrive.detail, arrive.tier) then return nil end
        for _, s in ipairs(list) do if not ns.Mugs.InRound(arrive.kind, arrive.detail, s.name) then return nil end end
        return NameList(list, 3) .. (arrive.again and " are in" or " joined in")   -- again: with the one who raised it
    end
    if #mates == 0 or #list > 1 then return nil end
    local s, all = list[1], { { you = true } }
    for _, w in ipairs(mates) do all[#all + 1] = w end
    return ({ "A round", "Two rounds", "A keg" })[arrive.tier or 1] .. " from " .. Inked(FirstName(s.name), s.class)
        .. " for " .. NameList(all, 3)
end
-- The list came after its mug: the card that's up says so.
function G.RoundCame(kind, detail)
    if arrive and arrive.state == "shown" and not (arrive.answered or arrive.sample) and arrive.kind == kind and (arrive.detail or "") == (detail or "") then
        ApplyArriveText()
        G.Redock()
    end
end

ApplyArriveText = function()
    if not arrive then return end
    arrive.line:SetText(arrive.isBack and "Cheers!" or G.Headline(arrive.reason))
    local mates = not arrive.sample and ns.Mugs and ns.Mugs.RoundMates(arrive.kind, arrive.detail, arrive.senders, arrive.tier) or {}
    arrive.why:SetText(RoundWords(mates) or FormatSenders(arrive.senders, arrive.tier, arrive.isBack))
    arrive.icon:SetTexture(ART .. (arrive.isBack and "mug2" or (G.TIER[arrive.tier or 1] or G.TIER[1]).tex))
    arrive.icon:Show()
    arrive.back:SetShown(not arrive.isBack)
    local n = #arrive.senders
    arrive.back:SetText(#mates > 0 and ns.Mugs.BigRound(arrive.kind, arrive.detail, arrive.tier) and "Join in" or n > 1 and ("Raise back (" .. n .. ")") or "Raise back")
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

QueueEntry = function(entry)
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

-- Someone's away: those who are in clink once nobody new has come for a while.
local function RoundWait(kind, detail)
    local M = ns.Mugs
    local _, _, who, p = M.RoundIn(kind, detail)
    if not who then return end
    p.tok = (p.tok or 0) + 1
    local tok, tries = p.tok, 0
    local function Late()
        local _, _, who2, p2 = M.RoundIn(kind, detail)
        if not who2 or p2 ~= p or p.tok ~= tok then return end
        tries = tries + 1
        if M.InCombat() or ArriveBusy() then
            if tries < 6 then C_Timer.After(G.ROUND_QUIET, Late) end
            return
        end
        G.LateCheers(who2, kind, detail)
    end
    C_Timer.After(G.ROUND_QUIET, Late)
end
-- Everyone's in: the whole group clinks, once a round, on each one's screen.
local function GroupCheers(card, kind, detail, tier, silent, onImpact)
    local M = ns.Mugs
    if not M or (arrive and arrive.sample) or (tier or 1) < 3 then return false end
    local n, all = M.RoundIn(kind, detail)
    RoundWait(kind, detail)
    if not all then return false end
    M.RoundCheered(kind, detail)
    if arrive and arrive.state == "shown" and arrive.isBack then arrive.left = math.max(arrive.left or 0, CHEERS_FOR) end
    G.RoundClink(card, n, tier, silent, onImpact)
    return true
end
G.GroupCheers = GroupCheers
G.ROUND_QUIET = 10   -- seconds with nobody new

local function MergeSender(from, tier, back)
    AddUniqueSender(arrive.senders, { name = from.name, class = from.class, tier = tier or 1 })
    arrive.tier = math.max(arrive.tier or 1, tier or 1)
    arrive.from = arrive.senders[1]
    if arrive.state == "flying" then
        -- Still in the 0.28 s Fly arc: ShowCard() will render all merged senders on impact
        if back and ns.Mugs and not arrive.sample then RoundWait(arrive.kind, arrive.detail) end
        return
    end
    if not back then
        arrive.left, arrive.maxLeft = ARRIVE_FOR, ARRIVE_FOR
    elseif #arriveQueue == 0 then   -- a Cheers stays short, and doesn't hold up a mug behind it
        arrive.left, arrive.maxLeft = CHEERS_FOR, CHEERS_FOR
    end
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
    if not (back and GroupCheers(arrive, arrive.kind, arrive.detail, tier, true)) then ChainFly(tier) end
end

local function ShowArriveCard(entry, sample)
    if not arrive then CreateArrive() end
    CancelNudge(arrive)
    if arrive.float then arrive.float:Hide() end
    arrive.sample = sample and true or nil
    arrive.hovered = false
    arrive.answered = nil
    arrive.isBack = entry.back and true or nil
    arrive.again = entry.again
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
        Timer(arrive, arrive.isBack and CHEERS_FOR or ARRIVE_FOR, nil, { quiet = true, noFlash = true, glideRight = true, elastic = true, hideCount = arrive.isBack and true or false })
        if sample then
            G.hidePip, G.landing = nil, nil
            G.CounterRefresh()
        else
            for _, s in ipairs(arrive.senders) do G.Keep(s, not entry.again) end   -- again: counted as they came
        end
        if not arrive.isBack then arrive.lastSoundAt = GetTime()
        elseif not sample and #arrive.senders > 1 then   -- the last ones joined while the first was in the air
            C_Timer.After(BT4 - BT1, function()
                if arrive.state == "shown" and arrive.isBack then GroupCheers(arrive, arrive.kind, arrive.detail, arrive.tier, true) end
            end)
        end
    end
    local function Clink(to)
        if entry.again then
            ns.Mugs.RoundCheered(arrive.kind, arrive.detail)
            return G.RoundClink(to, #arrive.senders + 1, 1, true, ShowCard)
        end
        if arrive.isBack and GroupCheers(to, arrive.kind, arrive.detail, arrive.tier, true, ShowCard) then return end
        Fly(to, ShowCard, arrive.tier, arrive.isBack, arrive.isBack)
    end

    local anchor = ActiveHUD()
    if anchor then
        arrive.state = "flying"
        G.hidePip = true
        G.CounterRefresh()
        Clink(anchor)
    else
        -- no panel: the counter comes, the mug clinks off it and lands in it
        -- as the number goes up, and the card opens under it
        arrive.state = "flying"
        G.hidePip, G.landing = true, sample and 0 or #arrive.senders
        local up = G.Strip()
        G.CounterRefresh()
        local function Go()
            Clink(ActiveHUD() or G.Strip() or arrive)
        end
        if up or not (ns.Boxes and ns.Boxes.SLIDE_T > 0) then Go() else C_Timer.After(ns.Boxes.SLIDE_T + 0.05, Go) end
    end
end

ShowNextQueued = function()
    if #arriveQueue == 0 or (ns.Mugs and ns.Mugs.InCombat()) then   -- after a fight: M.FlushArrive
        UpdateQueueBadge()
        return
    end
    local at = 1   -- a mug to answer goes before a Cheers
    for i, q in ipairs(arriveQueue) do if not q.back then at = i break end end
    local nextItem = table.remove(arriveQueue, at)
    UpdateQueueBadge()
    ShowArriveCard(nextItem, false)
end

-- The group's cheers for those who are in, with a card that names them.
function G.LateCheers(who, kind, detail)
    ShowArriveCard({ from = who[1], senders = who, back = true, tier = 3, kind = kind, detail = detail, again = true }, false)
end

function G.Next()
    if not ArriveBusy() then ShowNextQueued() end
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
function G.Raise(who, why, back, tier, kind, detail, typed, origin)
    if not who then return false end
    local M = ns.Mugs
    if not typed and M then M.Emote(who) end
    local ok = false
    if M then
        ok = M.Send(who, kind or "toast", detail or "", back, tier) and true or false
        if ok then M.Record(who, kind or "toast", "gave") end
    end
    if ok and not back and SendOut and origin ~= false then   -- false: another's mug already flew (a round for several)
        SendOut(origin or ActivePip(), tier)
    end
    G.CounterRefresh()
    return ok
end
