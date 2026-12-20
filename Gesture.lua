-- Warpath: Gesture
-- 3.10, the first player-to-player gesture: raise a mug to a companion
-- (Joe 21:50Z Dec 18 picked sketch B with C: "more reasons for B to occur";
-- round 3 approved 22:52Z). This file draws it; Mugs.lua decides when, to
-- whom, sends it and keeps the counts.
--
--  * The offer: at a good moment with a companion (a party member,
--    guildmate or ally), a small block drops under the war table for 10 s:
--    "<name> reached 60!" [Raise a mug]. Ignore it and it goes. Out of
--    combat only; in dungeons and battlegrounds only at the end.
--  * Raising plays the game's own emote at them (/toast, or /drink on
--    Forever, which has no /toast; players nearby see it), and sends the
--    gesture by whisper (Mugs.Send), so only Warpath users see the mug
--    arrive. Typing /toast at a companion does the same (Warpath registers
--    /toast where the client has none).
--  * The arrival: the mug slides in from the screen's right edge to the war
--    table and clinks against it; a block under the table says who, and why
--    ("for the run in Lower Blackrock Spire"), with [Raise back] for 20 s.
--  * The counter (3.11): a strip on top of the war table, every mug ever,
--    both ways; its hover lists who you raised mugs with (this campaign's
--    kept on the campaign, db.campaign.mugs). Per-pair records and the stat
--    keeper's counts are Mugs.lua's.
--
-- Style guide 6b: tooltip face, gold edge, game fonts, grey for the small
-- print; modular blocks joined under the war table.
local ADDON, ns = ...
local S = ns.S

local G = {}
ns.Gesture = G
local ART = "Interface\\AddOns\\" .. ADDON .. "\\Art\\hud\\"
local W, OFFER_H, ARRIVE_H = 210, 90, 76
-- Joe 05:31Z Dec 19 ("make mug more obvious. bigger. A route"): the block's mug
-- is 36 units (was 24), and the arrival leads with the reason (sketch A).
local ICON, TX = 36, 52   -- the mug's size; where the words start, right of it
G.ICON = ICON
local OFFER_FOR, ARRIVE_FOR = 10, 20
local GREY = { 0.63, 0.63, 0.63 }

-- Sounds (Joe picked C "Quiet clink" 23:02Z Dec 18; sound engineer's
-- sound/mug-gesture/HANDOFF.md): one per arrival, nothing on cheers, the
-- glide, Not now or the time-out. Kits through ns.UISound; the keg is a file
-- id, played the same way behind the Play sounds setting. Ids unverified on
-- Forever until Joe hears them; a missing one stays silent.
ns.SOUNDS = ns.SOUNDS or {}
ns.SOUNDS.mug = {
    offer = { "PUT_DOWN_GEMS", 1204 },
    { "PICK_UP_GEMS", 1221 },        -- one mug lands
    { "PUT_DOWN_GEMS", 1204 },       -- two mugs
    { file = 567567 },               -- a keg (sound/interface/pickup/putdownwoodlarge.ogg)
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

-- The moments that offer a mug, their ranks and limits: Mugs.lua (the stat
-- keeper's list, stat-keeper/mug-moments/MOMENTS.md). The moment's kind and
-- detail travel with the mug, and the receiver words the reason.

-- The stat keeper's counts (Joe 22:15Z), and three "Not now"s in a row on
-- one moment mute it for the session (Mugs.Answered).
-- What the Raise button does, in the offer's hover: the emote the client has
-- (Forever has no /toast; Mugs.EmoteToken picks /drink there)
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

local function Block(name, h)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    f:SetSize(W, h)
    f:SetClampedToScreen(true)   -- never past the screen's edge, whatever the war table's place
    f:SetBackdrop({
        bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
        edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
        tile = true, tileSize = 16, edgeSize = 16,
        insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    f:SetBackdropColor(0.05, 0.03, 0.02, 0.85)
    f:SetBackdropBorderColor(1, 0.82, 0, 0.9)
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
    -- the time left, a thin gold line along the foot (as B2's)
    f.bar = f:CreateTexture(nil, "ARTWORK")
    f.bar:SetColorTexture(1, 0.82, 0, 0.8)
    f.bar:SetHeight(2)               -- Joe 22:40Z: show when it goes (line + seconds)
    f.bar:SetPoint("BOTTOMLEFT", 8, 5)
    f.count = f:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    f.count:SetPoint("TOPRIGHT", -10, -11)
    f.count:SetTextColor(unpack(GREY))
    f:Hide()
    if ns.Boxes then ns.Boxes.Register(f) end   -- 3.11: drags on its own (HudBoxes.lua)
    return f
end

local function Button(f, label, w, point, x)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetSize(w or 112, 20)  -- the grudge offer's widths (112 / 74), so the column lines up
    b:SetPoint(point or "BOTTOMRIGHT", x or -10, 9)
    b:SetText(label)
    return b
end

-- 3.10.2 fix (Joe 00:52Z Dec 20, "the mug messages get cut off"): a line
-- never ends in "...". The two-line cap cut 42 of the 126 moment lines in
-- the client's Friz with a 12-letter name (and the grey "Two mugs from"
-- line, which didn't wrap at all). Every line now wraps in full and the
-- block grows to hold it; two lines look as round 3 did.
local LINE, SMALL_LINE = 16, 12   -- a line's pitch at 14 and at the small print's 10
local function Lines(fs)
    local n = fs.GetNumLines and fs:GetNumLines()
    if type(n) == "number" and n >= 1 then return n end
    local h = fs:GetStringHeight() or 0   -- no GetNumLines: count by height
    return math.max(1, math.floor((h + 4) / LINE + 0.5))
end
G.Lines = Lines

local function Inked(name, class)
    local r, g, b = 1, 0.82, 0
    if class then r, g, b = ns.ClassColor(class) end
    return ("|cff%02x%02x%02x%s|r"):format(r * 255, g * 255, b * 255, name)
end

-- Joined under the lowest block of the war table's column (offer, ally
-- request, sightings), over the table when there's no room.
-- 3.11: a block you moved goes to its own spot instead (HudBoxes.lua), and
-- with the table hidden (a dungeon, a raid) the column starts at the
-- table's top, under the mug counter.
local function Dock(f)
    local Bx = ns.Boxes
    if Bx and Bx.Place(f) then return end
    local hudShown = S.hud and S.hud:IsShown()
    -- 3.10.2: boxes can be sized, so edges are compared in screen units
    local function K(x) return Bx and Bx.K(x) or 1 end
    local function Edge(x, v) return v and v * K(x) end
    local low, lowB = S.hud, S.hud and Edge(S.hud, hudShown and S.hud:GetBottom() or S.hud:GetTop())
    -- the arrival goes under the offer, never the other way round (no loop)
    for _, n in ipairs({ "WarpathGrudgeOffer", "WarpathAllyAsk", "WarpathSightings", "WarpathMugOffer" }) do
        local b = _G[n]
        if b and b ~= f and b:IsShown() and not (f:GetName() == "WarpathMugOffer" and n == "WarpathMugOffer")
            and not (Bx and not Bx.Joined(b)) then
            local bot = Edge(b, b:GetBottom())
            if bot and (not lowB or bot < lowB) then low, lowB = b, bot end
        end
    end
    local k = K(f)
    f:ClearAllPoints()
    if low == S.hud and not hudShown then
        f:SetPoint("TOPLEFT", S.hud, "TOPLEFT", 0, 0)
    elseif lowB and lowB < f:GetHeight() * k + 6 then
        f:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 3 / k)
    else
        f:SetPoint("TOPLEFT", low, "BOTTOMLEFT", 0, -3 / k)
    end
end

-- Round 3 (Joe 22:40Z): every block comes in with some fun and leaves the
-- same way. In: it slides in from 120 units left of its place (fading in) to under
-- the war table (0.35 s, a small overshoot), its mug thunks into the icon
-- (1.7x to 1x, a small clink) and the edge flashes gold once. Then a
-- countdown (seconds at the top right + the draining line). Out (time up,
-- or answered): it slides back out to the left, fading (0.3 s).
local IN, OUT = 0.35, 0.30
local function Place(f, dx)
    local p, rel, rp, x, y = unpack(f.home)
    f:ClearAllPoints()
    f:SetPoint(p, rel, rp, x + dx, y)
end

-- 3.10.1 fix (Joe 22:57Z Dec 19, the welcome mug "off screen"): a block
-- docked under one that slides out went out with it, and stayed there (a
-- hidden frame keeps its place), half off the screen's left edge. When a
-- block leaves, the other one is pinned where it stands, level with the war
-- table's left edge; once the block is gone, the column closes up (Redock).
-- 3.11: any box snapped to the leaving one (HudBoxes.lua) is pinned where it
-- stands too, and goes back to its spot once the block has gone.
local UNHOOK = { "WarpathMugOffer", "WarpathMugArrive", "WarpathGrudgeOffer", "WarpathAllyAsk", "WarpathGrudgeSight", "WarpathMugCounter", "WarpathSightings" }
local function Unhook(f)
    local hud, top = S.hud, S.hud and S.hud:GetTop()
    for _, n in ipairs(UNHOOK) do
        local o = _G[n]
        if o and o ~= f and o:IsShown() and hud and top and select(2, o:GetPoint()) == f then
            -- 3.10.2: in screen units (boxes can be sized), then in o's own
            local Bx = ns.Boxes
            local ko, kh = Bx and Bx.K(o) or 1, Bx and Bx.K(hud) or 1
            local oTop = (o:GetTop() and o:GetTop() * ko) or top * kh
            local oLeft, hLeft = o:GetLeft(), hud:GetLeft()
            o:ClearAllPoints()
            o:SetPoint("TOPLEFT", hud, "TOPLEFT", (oLeft and hLeft) and (oLeft * ko - hLeft * kh) / ko or 0, (oTop - top * kh) / ko)
            if o.home then o.home = { o:GetPoint() } end   -- a slide still under way goes on from here
        end
    end
end

G.Unhook = Unhook   -- 3.10.2: every box slides out now (HudBoxes.lua B.Slide)

local function Leave(f)
    if f.phase == "out" then return end
    f.phase, f.pt = "out", 0
    Unhook(f)
end

local function Timer(f, secs, onTimeUp, noFlash)
    f.home = { f:GetPoint() }
    f.left, f.phase, f.pt = secs, "in", 0
    local far = -120     -- AD 22:47Z: from just past the table's left edge, fading in (the block stays with its table)
    Place(f, far)
    f.count:SetText(secs .. (f.countS or ""))
    f.bar:SetWidth(W - 16)
    f:SetScript("OnUpdate", function(self, el)
        self.pt = self.pt + el
        if self.phase == "in" then
            local u = math.min(1, self.pt / IN)
            local e = 1 - (1 - u) ^ 3
            Place(self, far * (1 - e) + 8 * math.sin(math.pi * u) * (1 - u))   -- a small overshoot
            self:SetAlpha(u)
            -- the mug thunks into the icon, then a small clink and one gold flash
            self.icon:SetSize(ICON * (1.7 - 0.7 * e), ICON * (1.7 - 0.7 * e))
            if u >= 1 then
                self.phase, self.pt = "wait", 0
                if not noFlash then   -- the arrival's flash is the table's (AD 22:47Z: one flash at a time)
                    if G.Clink then G.Clink(self.icon, 40, 4) end
                    Play(ns.SOUNDS.mug.offer)
                    self:SetBackdropBorderColor(1, 0.84, 0.1, 1)
                end
            end
        elseif self.phase == "wait" then
            if self.pt > 0.25 then self:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
            if self.sample then el = 0 end   -- a tour sample holds still (Tour.lua)
            self.left = self.left - el
            self.count:SetText(math.max(1, math.ceil(self.left)) .. (self.countS or ""))
            self.bar:SetWidth(math.max(1, (W - 16) * self.left / secs))
            if self.left <= 0 then
                if onTimeUp then onTimeUp() end
                Leave(self)
            end
        else -- out
            local u = math.min(1, self.pt / OUT)
            Place(self, far * u * u)
            self:SetAlpha(1 - u)
            if u >= 1 then
                Place(self, 0)   -- 3.11: a hidden block keeps its own place (boxes snapped to it stay put)
                self:Hide() self:SetAlpha(1) self:SetScript("OnUpdate", nil)
                self.phase = nil
                -- the column closes up, the moved boxes go back to their spots
                if ns.Boxes then ns.Boxes.Relayout() elseif G.Redock then G.Redock() end
            end
        end
    end)
end
G.Leave = Leave

---------------------------------------------------------------------------
-- The offer (sender)
---------------------------------------------------------------------------
local offer
local function CreateOffer()
    offer = Block("WarpathMugOffer", OFFER_H)
    offer.line = offer.Text("GameFontNormal", -9)
    -- AD 05:37Z: the offer leads with the reason the same way, gold at 14
    do local font, _, flags = GameFontNormal:GetFont() offer.line:SetFont(font, 14, flags) end
    offer.line:SetWordWrap(true)     -- long reasons take a second line (fit by structure, never shrink)
    -- 3.10.2: no line cap (it cut long reasons with "..."); the block grows instead
    -- Joe 22:07Z: a way to say no (it also goes by itself after 10 s)
    offer.raise = Button(offer, "Raise a mug", 112, "BOTTOMLEFT", 10)
    offer.countS = " s"
    -- the countdown sits under the mug, so the reason keeps the full width
    offer.count:ClearAllPoints()
    offer.count:SetPoint("TOP", offer.icon, "BOTTOM", 0, -1)
    offer.raise:SetScript("OnClick", function()
        if offer.sample then return end   -- a tour sample: inert
        G.Count(offer.kind, "raised")
        G.Raise(offer.who, offer.why, nil, offer.tier, offer.kind, offer.detail)
        Leave(offer)
    end)
    offer.no = Button(offer, "Not now", 74, "BOTTOMRIGHT", -10)
    offer.no:SetScript("OnClick", function() if offer.sample then return end G.Count(offer.kind, "declined") Leave(offer) end)
    offer:EnableMouse(true)
    offer:SetScript("OnEnter", function(self)
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Raise a mug to " .. (self.who and self.who.name or "?"), 1, 0.82, 0)
        GameTooltip:AddLine(G.EmoteWords() .. ", and a mug lands on their screen.", 1, 1, 1, true)
        GameTooltip:AddLine("Not now, or leave it: it goes by itself in 10 s.", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end)
    offer:SetScript("OnLeave", GameTooltip_Hide)
end

-- who: { name, class }; why: the offer's line (Mugs.Words); kind, detail:
-- the moment, sent with the mug. sample: the tour's (Tour.lua): nothing is
-- counted, it holds still, its buttons do nothing, no centre cue.
local MUG_WORDS = { { "Raise a mug?", "A mug for you" }, { "Raise two mugs?", "Two mugs for you" }, { "Roll out a keg?", "A keg for you" } }
function G.Offer(who, why, tier, kind, detail, sample)
    if (InCombatLockdown and InCombatLockdown()) or not S.hud then return end
    if not offer then CreateOffer() end
    offer.sample = sample and true or nil
    offer.who, offer.why, offer.tier, offer.kind, offer.detail = who, why, tier, kind, detail
    offer.icon:SetTexture(ART .. (G.TIER[tier or 1] or G.TIER[1]).tex)
    -- the button follows the rung (AD 22:21Z)
    offer.raise:SetText(({ "Raise a mug", "Raise two mugs", "Roll out a keg" })[tier or 1] or "Raise a mug")
    -- the line names them by first name (AD 23:16Z); plain find: a name is not a pattern
    local first = who.name:match("^%s*(%S+)") or who.name
    local at, to = why:find(first, 1, true)
    offer.line:SetText(at and (why:sub(1, at - 1) .. Inked(first, who.class) .. why:sub(to + 1)) or why)
    -- the 36-unit mug sets the height; two lines fit beside it, and a longer
    -- reason makes the block taller (3.10.2), clear of the buttons
    offer:SetHeight(math.max(OFFER_H, 9 + Lines(offer.line) * LINE + 8 + 29))
    offer:Show()
    Dock(offer)
    if not sample then G.Count(offer.kind, "offered") end   -- stat keeper: does each moment fire? (22:15Z)
    Timer(offer, OFFER_FOR, function() if not offer.sample then G.Count(offer.kind, "timed out") end end)
    G.Redock()
    -- 3.10.2: the centre cue, friendly green with a mug either side (Overlay.lua)
    local O = ns.Overlay
    if not sample and O and O.Cue then
        O.Cue(O.Tone({ title = (MUG_WORDS[tier or 1] or MUG_WORDS[1])[1], sub = why .. O.TABLE, mugs = true }, O.FRIENDLY))
    end
end

---------------------------------------------------------------------------
-- The arrival (receiver) and the clink
---------------------------------------------------------------------------
local arrive, fly
-- [Raise back], or (3.10.2, Joe 03:31Z Dec 20) a /drink typed at whoever
-- sent the open arrival: one mug back per arrival, then it slides out, as
-- the offer does (round 3: "time up, or answered"). typed: the emote has
-- already played. name: only answer if the arrival is from them.
function G.AnswerArrival(name, typed)
    if not (arrive and arrive:IsShown() and arrive.from) or arrive.answered or arrive.isBack or arrive.sample then return false end
    local M = ns.Mugs
    if name and M and M.Key(name) ~= M.Key(arrive.from.name) then return false end
    arrive.answered = true
    G.Raise(arrive.from, arrive.reason, true, arrive.tier, arrive.kind, arrive.detail, typed)
    Leave(arrive)
    return true
end
local function CreateArrive()
    arrive = Block("WarpathMugArrive", ARRIVE_H)
    -- Sketch A (Joe 05:31Z): the reason is the headline, big and bright; who
    -- sent it is a small grey line under it. The font never shrinks (AD
    -- 05:23Z); a reason longer than two lines makes the block taller (3.10.2).
    arrive.line = arrive.Text("GameFontNormal", -9)
    local font, _, flags = GameFontNormal:GetFont()
    arrive.line:SetFont(font, 14, flags)
    arrive.line:SetWordWrap(true)
    arrive.why = arrive.Text("GameFontHighlightSmall", -27)
    arrive.why:SetWordWrap(true)   -- 3.10.2: "Two mugs from <long name>" ran past the edge
    arrive.why:SetTextColor(unpack(GREY))
    -- the countdown sits on the button row, under the mug
    arrive.count:ClearAllPoints()
    arrive.count:SetPoint("BOTTOMLEFT", 12, 14)
    arrive.back = Button(arrive, "Raise back")
    -- the full name lives in the hover (the line shows the first name)
    arrive:EnableMouse(true)
    arrive:SetScript("OnEnter", function(self)
        if not self.from then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(Inked(self.from.name, self.from.class))
        if self.reason and self.reason ~= "" then GameTooltip:AddLine(self.reason, 0.63, 0.63, 0.63) end
        GameTooltip:AddLine("A mug only Warpath users see. Raise back plays " .. (ns.Mugs and ns.Mugs.EmoteSlash() or "/toast") .. " at them.", 1, 1, 1, true)
        GameTooltip:Show()
    end)
    arrive:SetScript("OnLeave", GameTooltip_Hide)
    arrive.countS = " s left"
    arrive.back:SetScript("OnClick", function() if arrive.sample then return end G.AnswerArrival() end)
    -- the flying mug and its clink, over everything, clicks pass through
    fly = CreateFrame("Frame", "WarpathMugFly", UIParent)
    fly:SetFrameStrata("HIGH")
    fly:SetSize(56, 56)
    fly:EnableMouse(false)
    fly.mug = fly:CreateTexture(nil, "ARTWORK")
    fly.mug:SetAllPoints()
    fly.mug:SetTexture(ART .. "mug")
    fly.clink = fly:CreateTexture(nil, "OVERLAY")
    fly.clink:SetTexture(ART .. "clink")
    fly.clink:SetBlendMode("ADD")
    fly.clink:SetSize(40, 40)
    fly.clink:SetPoint("CENTER", fly, "LEFT", 4, 4)
    fly.clink:SetAlpha(0)
    fly:Hide()
end

-- Round 2 (Joe 22:07Z: "a little too subtle"; never covering the screen).
-- 1.6 s, all beside the war table:
--  0.00-0.50 the mug (56 units) arcs in from a third of the screen out and
--            above, spinning from +30 to -10 degrees, fading in over 0.1 s;
--  0.50-0.65 THUNK: it squashes against the table's edge, the clink bursts
--            (80 units), six foam drops spray out and fall, the table's
--            border flashes bright gold, and the block drops in with a bounce;
--  0.65-1.15 cheers: the mug tips back once, like a toast;
--  1.15-1.60 it shrinks into the receipt mug by the table's title, up and
--            over the crest.
-- Round 3 (Joe 22:40Z): a longer pause after the thunk, the mug bigger before
-- it goes, and a slower trip into the counter.
local T1, T2, T3, T4, T5 = 0.50, 0.65, 1.25, 2.05, 2.85
local GROW = 1.4   -- Joe 05:38Z Dec 19: the flying mug bigger too (was 1.3)
-- Tiered mugs (Joe 22:14Z, rungs on a ladder; stat keeper's ladders in
-- MOMENTS.md): rung 1 one mug, rung 2 two mugs clinking, rung 3 a keg. The
-- higher the rung, the bigger the arrival; same path and timing.
G.TIER = {
    -- Joe 05:38Z Dec 19 ("bigger, the animated part too"): 1.5x the r3 sizes
    { tex = "mug",  size = 84,  burst = 120, drops = 6 },
    { tex = "mug2", size = 96,  burst = 144, drops = 8 },
    { tex = "keg",  size = 108, burst = 168, drops = 10 },
}
local drops = {}
local function Rot(tex, deg) if tex.SetRotation then tex:SetRotation(math.rad(deg)) end end
local function Fly(onLand, pipAt, tier)
    local R = G.TIER[tier or 1] or G.TIER[1]
    local MUGSZ = R.size
    fly.mug:SetTexture(ART .. R.tex)
    -- AD 05:41Z: at its biggest the mug's top never rises above the war table's
    -- top edge (players read their meters above it mid-fight)
    local x1, y1 = S.hud:GetRight(), S.hud:GetTop() - math.max(34, MUGSZ * GROW / 2 + 2)
    local x0, y0 = x1 + UIParent:GetWidth() / 3, y1 + 120
    local px, py = pipAt()
    for i = 1, 10 do
        drops[i] = drops[i] or fly:CreateTexture(nil, "OVERLAY")
        drops[i]:SetTexture(ART .. "foam")
        drops[i]:Hide()
    end
    fly.t = 0
    fly:SetAlpha(0)
    fly:Show()
    local landed
    fly:SetScript("OnUpdate", function(self, el)
        self.t = self.t + el
        local t = self.t
        local x, y, w, h, deg = x1, y1, MUGSZ, MUGSZ, 0
        if t < T1 then
            local u = 1 - (1 - t / T1) ^ 2
            x, y = x0 + (x1 - x0) * u, y0 + (y1 - y0) * u * u + 30 * math.sin(math.pi * u)
            deg = 30 - 40 * u
            self:SetAlpha(math.min(1, t / 0.1))
        elseif t < T2 then
            local u = (t - T1) / (T2 - T1)
            w, h = MUGSZ * (1.18 - 0.18 * u), MUGSZ * (0.84 + 0.16 * u)
            deg = -10 * (1 - u)
            if not landed then landed = true Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1]) onLand() end
        elseif t < T3 then           -- cheers: it tips back once and grows to 1.3x
            local u = (t - T2) / (T3 - T2)
            deg = 25 * math.sin(math.pi * u)
            w = MUGSZ * (1 + (GROW - 1) * (1 - (1 - u) ^ 2)) h = w
        elseif t < T4 then           -- the pause: big, with a slow bob
            w = MUGSZ * GROW h = w
            y = y1 + 3 * math.sin(2 * math.pi * (t - T3) / (T4 - T3))
        elseif t < T5 then           -- then it shrinks into the counter, up and over the crest
            local v = (t - T4) / (T5 - T4)
            local u = v < 0.5 and 2 * v * v or 1 - 2 * (1 - v) ^ 2
            x, y = x1 + (px - x1) * u, y1 + (py - y1) * u + 40 * math.sin(math.pi * u)
            w = MUGSZ * GROW + (16 - MUGSZ * GROW) * u
            h = w
        else
            self:Hide() self:SetScript("OnUpdate", nil)
            if G.counter then G.counter.t:Show() end
            if G.pip then G.pip.t:Show() end
            return
        end
        self:ClearAllPoints()
        self:SetPoint("LEFT", UIParent, "BOTTOMLEFT", x, y)
        self:SetSize(w, h)
        Rot(self.mug, deg)
        -- the clink and the foam
        local c = t - T1
        if c > 0 and c < 0.4 then
            local u = c / 0.4
            self.clink:SetAlpha(1 - u)
            self.clink:SetSize(R.burst * (0.5 + 0.5 * u), R.burst * (0.5 + 0.5 * u))
            for i, d in ipairs(drops) do
                if i > R.drops then break end
                local a = math.rad(200 - (i - 1) * 220 / (R.drops - 1))
                d:ClearAllPoints()
                local k = R.size / 56   -- the spray grows with the mug (05:38Z)
                d:SetPoint("CENTER", self, "LEFT", math.cos(a) * 70 * k * u + 8, (math.sin(a) * 70 * u + 30 * u - 90 * u * u) * k)
                d:SetSize(9 * k, 9 * k)
                d:SetAlpha(1 - u)
                d:Show()
            end
            -- the table's border flashes a deeper, saturated gold (never toward white)
            if c < 0.25 then S.hud:SetBackdropBorderColor(1, 0.84, 0.1, 1) end   -- once, 0.25 s (AD 22:15Z)
        elseif c >= 0.4 and self.clink:GetAlpha() > 0 then   -- the border returns through the heat rule (red stays red)
            self.clink:SetAlpha(0)
            for _, d in ipairs(drops) do d:Hide() end
            if ns.SightRefresh then ns.SightRefresh() else S.hud:SetBackdropBorderColor(1, 0.82, 0, 0.9) end
        end
    end)
end

-- A small clink on a block's icon (its entrance)
function G.Clink(icon, size, n)
    local f = icon:GetParent()
    f.clink = f.clink or f:CreateTexture(nil, "OVERLAY")
    f.clink:SetTexture(ART .. "clink") f.clink:SetBlendMode("ADD")
    f.clink:SetPoint("CENTER", icon, "CENTER")
    f.clink:SetSize(size, size) f.clink:SetAlpha(1)
    local t = 0
    C_Timer.NewTicker(0.02, function(tk)
        t = t + 0.02
        f.clink:SetAlpha(math.max(0, 1 - t / 0.3))
        f.clink:SetSize(size * (0.6 + t), size * (0.6 + t))
        if t >= 0.3 then tk:Cancel() end
    end)
end

-- The arrival's headline: the reason in plain words, said to you. A line that
-- doesn't start with "for " is already a headline (the funny ones: "You rolled
-- 99 and still lost") and shows as it is; the old "for ..." lines are turned
-- round here, so every moment reads as a headline.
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

-- from: { name, class }; reason: their reason line, said from your side
-- ("for the run in Lower Blackrock Spire"); back: it answers your mug
function G.Arrive(from, reason, back, tier, kind, detail, sample)
    if not S.hud then return end
    if not arrive then CreateArrive() end
    arrive.sample = sample and true or nil   -- the tour's: inert (G.Offer)
    arrive.from, arrive.reason, arrive.tier, arrive.kind, arrive.detail = from, reason, tier, kind, detail
    arrive.answered, arrive.isBack = nil, back and true or nil   -- a "Cheers!" can't be raised back
    local function Land()
        local from_ = ({ "A mug from ", "Two mugs from ", "A keg from " })[tier or 1] or "A mug from "
        local first = from.name:match("^%s*(%S+)") or from.name   -- first name on the HUD (AD 23:16Z)
        arrive.line:SetText(back and "Cheers!" or G.Headline(reason))
        arrive.why:SetText((back and "One back from " or from_) .. Inked(first, from.class))
        arrive.back:SetShown(not back)
        arrive.icon:SetTexture(ART .. (G.TIER[tier or 1] or G.TIER[1]).tex)
        -- each line past the first moves the grey line down and the block
        -- grows by as much (3.10.2: no cap, so nothing is cut)
        local more = (Lines(arrive.line) - 1) * LINE
        arrive.why:ClearAllPoints()
        arrive.why:SetPoint("TOPLEFT", TX, -27 - more)
        more = more + (Lines(arrive.why) - 1) * SMALL_LINE
        arrive:SetHeight((back and 54 or ARRIVE_H) + more)
        arrive:Show()
        Dock(arrive)
        Timer(arrive, back and 4 or ARRIVE_FOR, nil, true)
        if back then arrive.count:SetText("") end
        G.Redock()
        if sample then G.hidePip = nil G.CounterRefresh() else G.Keep(from) end
        -- 3.10.2: the centre cue (friendly green, a mug either side)
        local O = ns.Overlay
        if not sample and O and O.Cue then
            local title = back and "Cheers!" or (MUG_WORDS[tier or 1] or MUG_WORDS[1])[2]
            local said = back and ("One back from " .. first)
                or ((reason or "") ~= "" and ("From " .. first .. ", " .. reason) or ("From " .. first))
            O.Cue(O.Tone({ title = title, sub = said .. O.TABLE, mugs = true }, O.FRIENDLY))
        end
    end
    if S.hud and S.hud:IsShown() then
        G.hidePip = true
        G.CounterRefresh()   -- the counter's there to catch it (its own mug hidden till then)
        Fly(Land, function()
            local p = G.pip
            local l, t, b = p and p:IsShown() and p:GetLeft(), p and p:GetTop(), p and p:GetBottom()
            if l and t and b then return l + 8, (t + b) / 2 end
            local tt = S.hud.title
            return (tt:GetRight() or S.hud:GetLeft() + 60) + 6, S.hud:GetTop() - 18
        end, tier)
    else
        Play(ns.SOUNDS.mug[tier or 1] or ns.SOUNDS.mug[1])   -- no war table to fly to: the sound at once
        Land()
    end
end

---------------------------------------------------------------------------
-- The mug counter. Its number is every mug raised, both ways, ever (Joe
-- 23:24Z Dec 18: "an overall total"); this campaign's are still kept on the
-- campaign and named in the hover.
-- 3.11 (Joe 23:08Z Dec 19, "the mug COUNTER"; 23:41Z "should naturally sit on
-- top of warpath main HUD window"; picked C 23:44Z; 23:45Z "not popped up
-- DURING the instance unless someone sends you a mug or you can send one"):
-- its own strip, the war table's width, on top of the table: the mug, "N
-- mugs" and who you've raised the most with. It shows with the table, and
-- otherwise (a dungeon, a raid, the table switched off) only while a mug
-- block is up. It drags and snaps like the other boxes (HudBoxes.lua).
-- 3.10.2 (Joe 05:40Z Dec 20: "integrate the MUG counter into the main HUD
-- window as before, and have this current one open when someone sends you
-- a mug in instanced areas"): with the war table up, the count is the
-- pip by the table's title again (the mug, the number), the hover as the
-- strip's. The strip only shows with the table away (a dungeon, a raid,
-- the table switched off) while a mug block is up.
---------------------------------------------------------------------------
local counter, pip
G.TIP_ROWS = 10   -- companions named in the counter's hover
G.raised = {}     -- this campaign: name -> { class, n } (db.campaign.mugs)
G.COUNTER_W, G.COUNTER_H = W, 44
local function Campaign()
    local c = ns.db and ns.db.campaign
    if type(c) ~= "table" then return G.raised end
    c.mugs = type(c.mugs) == "table" and c.mugs or {}
    return c.mugs
end

-- everyone you've raised mugs with, most first, then by name (a steady order)
local function Mates()
    local list = {}
    for _, p in pairs(ns.Mugs and ns.Mugs.Pairs() or {}) do
        local n = (p.g or 0) + (p.r or 0)
        if n > 0 and p.n then list[#list + 1] = { name = p.n, class = p.c, n = n } end
    end
    table.sort(list, function(a, b)
        if a.n ~= b.n then return a.n > b.n end
        return a.name < b.name
    end)
    return list
end
G.Mates = Mates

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
    -- the count in white, as the table's figures (AD 23:12Z)
    counter.n = counter:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    counter.n:SetTextColor(1, 1, 1)
    counter.n:SetPoint("LEFT", counter.t, "RIGHT", 8, 0)
    -- who you've raised the most with, grey and smaller, 8 units on (AD 23:42Z)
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

function G.CounterTip(self)
    do
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine("Mugs raised, all time", 1, 0.82, 0)
        local list = Mates()
        for i, e in ipairs(list) do
            if i > G.TIP_ROWS then
                GameTooltip:AddLine(("and %d more"):format(#list - G.TIP_ROWS), 0.63, 0.63, 0.63)
                break
            end
            GameTooltip:AddDoubleLine(Inked(e.name, e.class), tostring(e.n), 1, 1, 1, 1, 1, 1)
        end
        local camp = 0
        for _, x in pairs(G.raised) do if type(x) == "table" then camp = camp + (x.n or 0) end end
        if camp > 0 then GameTooltip:AddLine(("This campaign: %d"):format(camp), 0.63, 0.63, 0.63) end
        GameTooltip:AddLine("Kept in your Chronicle.", 0.63, 0.63, 0.63)
        GameTooltip:Show()
    end
end

-- the pip by the war table's title (as before 3.11): the mug and the number
local function CreatePip()
    pip = CreateFrame("Frame", "WarpathMugPip", S.hud)
    pip:SetSize(16, 16)
    pip:SetPoint("LEFT", S.hud.title, "RIGHT", 6, 1)
    pip.t = pip:CreateTexture(nil, "ARTWORK")
    pip.t:SetAllPoints()
    pip.t:SetTexture(ART .. "mug")
    pip.n = pip:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
    pip.n:SetPoint("LEFT", pip, "RIGHT", 3, -1)
    pip.n:SetTextColor(unpack(GREY))
    pip:EnableMouse(true)
    pip:SetScript("OnEnter", function(self) G.CounterTip(self) end)
    pip:SetScript("OnLeave", GameTooltip_Hide)
    G.pip = pip
    return pip
end

-- Words, place and whether it shows (see above).
function G.CounterRefresh()
    -- 3.10.2: the tour's mug step shows a SAMPLE count when you have none yet
    local total = (ns.Tour and ns.Tour.Sample("mugs")) or (ns.Mugs and ns.Mugs.Total() or 0)
    if total <= 0 or not S.hud then
        if counter then counter:Hide() end
        if pip then pip:Hide() end
        return
    end
    local p = pip or CreatePip()
    p.n:SetText(tostring(total))   -- the same number as the strip, 1 too (Joe 05:53Z Dec 20)
    p:SetShown(S.hud:IsShown())
    p.t:SetShown(not G.hidePip)   -- the flying mug lands in it at the end
    local c = counter or CreateCounter()
    c.n:SetText(total == 1 and "1 mug" or (total .. " mugs"))
    local mates = Mates()
    local top = mates[1]
    local first = top and (top.name:match("^%s*(%S+)") or top.name)
    -- a name that would run past the strip's edge is left off (never shrunk).
    -- "top" only once there's someone to be top of (Joe 05:49Z Dec 20, "How is
    -- the top wildcats here?" with one mug, one mate): "with X" for just one.
    c.top:SetText(first and ("\194\183  " .. (#mates > 1 and "top: " or "with ") .. Inked(first, top.class)) or "")
    local room = G.COUNTER_W - 10 - 28 - 8 - (c.n:GetStringWidth() or 0) - 8 - 12
    c.top:SetWidth(math.max(1, room))
    if (c.top:GetStringWidth() or 0) > room then c.top:SetText("") end
    local busy = (offer and offer:IsShown()) or (arrive and arrive:IsShown())
    c:SetShown(not S.hud:IsShown() and busy and true or false)
    if not c.dragging and not (ns.Boxes and ns.Boxes.Place(c)) then
        c:ClearAllPoints()
        c:SetPoint("BOTTOMLEFT", S.hud, "TOPLEFT", 0, 3 / (ns.Boxes and ns.Boxes.K(c) or 1))   -- 3 screen units at any size
    end
    c.t:SetShown(not G.hidePip)   -- the flying mug lands in it at the end
end

function G.Keep(who, count)
    G.raised = Campaign()
    if count ~= false then
        local r = G.raised[who.name] or { class = who.class, n = 0 }
        r.n, r.class = r.n + 1, who.class or r.class
        G.raised[who.name] = r
    end
    G.CounterRefresh()
    G.hidePip = nil
end

-- At login and /reload: the counter comes back by the title once any mug
-- has ever been raised.
function G.Restore()
    G.raised = Campaign()
    if ns.Mugs and ns.Mugs.Total() > 0 then G.Keep({ name = "" }, false) end
end
ns.OnBind(function()
    if C_Timer and C_Timer.After then C_Timer.After(1, function() pcall(G.Restore) end) end
end)

-- The column moved (a sighting, a grudge offer, an ally request came or
-- went; Hud.lua's SightRefresh calls this): the mug blocks dock again,
-- the offer first, then the arrival under it.
function G.Redock()
    for _, f in ipairs({ offer or false, arrive or false }) do
        if f and f:IsShown() and S.hud and not f.dragging then
            Dock(f)
            f.home = { f:GetPoint() }
        end
    end
end

---------------------------------------------------------------------------
-- Raising: the game's /toast (players nearby see it), the receipt, the
-- pair's record and the mug itself, by whisper (Mugs.lua). typed: you
-- typed /toast yourself, so the emote has already played.
---------------------------------------------------------------------------
function G.Raise(who, why, back, tier, kind, detail, typed)
    if not who then return end
    local M = ns.Mugs
    if not typed and M then M.Emote(who) end
    if M then M.Record(who, kind or "toast", "gave") end   -- first, so the counter counts it
    G.Keep(who)
    if M then M.Send(who, kind or "toast", detail or "", back, tier) end
end
